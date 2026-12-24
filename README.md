# Leaping Tiger

A 3D party brawler for our friend group: animal fighters knock each other off a floating arena with charged golf swings. Kung fu animals meet sumo meets battle golf. Words used here are defined in [GLOSSARY.md](GLOSSARY.md), and the big decisions are recorded in [docs/adr/](docs/adr/).

**Milestone 1 (current):** an online blockout duel. Simple panda and rabbit fighters, one flat arena and the full rules (swing, dodge, parry, balance, ring-out, sudden death, first to 3), played over a real dedicated server.

## Play

Requires [Godot 4.7](https://godotengine.org) (`brew install --cask godot` on Mac).

1. Open the project in Godot and press Play (or run `godot --path .`).
2. Press any key on the title, then **Play**. One player chooses **Host match**: their game hosts the Room (UDP port 7777; open or forward it if friends play over the internet). The others choose **Join** and type the host's address. To join a Room on a dedicated server instead (see below), type its address and the Room's 4-letter code. **Quick match** hosts a Room in your game and fills it with bots. **Training** (main menu) hosts one with a dummy, Master Bao, that stands still, swings at you or fights back: the Round never ends, and whoever is rung out stands again ([ADR 0012](docs/adr/0012-training-is-a-practice-match.md)).
3. Pick a fighter and press **Start match** once 2–4 fighters are in (add bots to fill places). In a match, **Esc** opens the match menu (the match keeps running; **Fighter select** ends it for everyone); after it, everyone votes for a **Rematch** or goes back to fighter select.

Free-for-all and Teams start each Round with **3 Stocks per fighter**. A Ring-out costs one Stock. Fighters with Stocks remaining return after a four-second countdown with full Balance. They flash white and are invulnerable for two seconds. Use the **Stocks** selector in fighter select to give everyone 1–9 Stocks per Round.

Select **Gongball** in fighter select to play Red against Jade on a 40 × 22 m pitch: send the ball into the other team's gong. The team with more gongs after 3 minutes wins; level, the next gong wins (Golden gong). After each gong everyone lines up for a kickoff. A full lob sails over fighters in the middle of its flight but never above a header's reach: trap-press as it reaches you to head it away, or stand in its path close to the striker or where it comes down and it bounces off you. Walls stand behind the gongs, but the sidelines are open: the ball bounces off the low rail, fighters knocked over it are rung out and return beside their own gong 3 s later. Every move plays the ball: a charged Swing lobs it (a lob that drops onto the gong counts), Swing while running across your aim to bend it, press right click (Gongball's trap and dribble button; Parry is Ctrl there) as it reaches you to trap it or head it, walk into it to dribble (sprint for a longer touch) or hold right click for a close dribble (a slow ball at your feet rolls there while you walk a little slower, until you let go, shoot, or an opponent's Swing knocks it free), and each Signature has its own way with it: the Rhino carries it on its horn and stomps a lob, the Kangaroo pockets it and kicks the hardest shot in the game, the Mouse scurries with it at her feet, the Duck floats it under her umbrella, the Elephant blows it from afar, the Tiger juggles it, the Crane spins it off with a bend, the Rabbit pops it straight up, and the Monkey's decoy blocks it.

Select **Boss Rush** to take on a Boss together: every fighter (1 to 4, bots too) is on one team against **Old Bristle, the Giant Boar**, on the big Bamboo Grove Shrine. The boar picks a fighter, winds up while its charge lane glows on the ground, then charges in a straight line and sends whoever it hits flying. Stand behind one of the cut-bamboo **Stumps** so the charge ends in it: the boar Crashes and is **Stunned** for a few seconds, the only time your strikes really hurt it. A charge needs a run-up to stun it, and each stump splinters after three crashes, so the fight has to move round the arena. The team shares **4 Stocks** (the team Stock pool): a Ring-out spends one, and the team loses when they are spent and nobody is left standing. Defeat the boar to win. The boar is drawn at 1.5 times its model's size (`BOAR_MODEL_SCALE`), about 5.7 m long. Tunables are the `BOSS_*`, `STUMP_*` and `BOAR_*` constants in `rules.gd` (ADR 0014).

Boss Rush is normally the **Ladder**: the team climbs every Boss in order (`Rules.BOSS_ORDER`), one Round a **Rung** on each Boss's own arena, in one Match. The team Stock pool carries from Rung to Rung, plus one Stock for each Boss beaten, and losing a Rung ends the run. Between Rungs a screen shows the Boss beaten, the Stocks carried over and the next Boss (everyone pressing Swing or Parry skips it). The Room's starting-rung picker can start a run higher up, so a long run can be split over a night. The Boss picker beside the mode also offers each Boss alone, for practice (ADR 0021).

The second is **Master Eight-Iron, the Giant Octopus**, a snobbish golf pro clinging to the stern of **the Drifting Junk**, a junk afloat on a misty sea with a solid mast in the middle. Four tentacles grip the rail, each holding a golf club. Before every swing it does a fussy **practice swing** while the arc it will sweep shows on the deck; then the club comes across that arc, hard. Hitting its armed tentacles or head does next to nothing (**BLOCKED**, and a snooty Taunt). Instead win a **Club clash**: while a tentacle swings its club glows, and a **timing ring** closes on the spot where it will land; Swing at the club as the ring meets it (it turns gold) and the club flies onto the deck. Any Swing will do (a charged one also Stuns it), and any **Parry** as the club lands on you knocks it loose too (no timing needed), and two of you clashing at once Stun it twice as long. Its first swing is a slow **lesson swing** with a "CLASH IT!" prompt. A **bare** tentacle lashes out harder, by turns a wide **sweep** that knocks you toward the rail and a **slam** down a long strip whose shockwave knocks you off Balance, but strikes can **sever** it for good; **caddy crabs** run fresh clubs to bare tentacles from its caddy bag, so knock them overboard (they nip you if you stand in their way). Its head never stops playing golf: from the start it drives **tee shots**, barrels rolling down a marked lane ("Fore!"; Swing at one to golf it back into its face, but an armed tentacle on that side keeps goal and swats it away, so disarm them first), and putts **chip shots** at whoever stands farthest away (a short aim line, then a golf ball: Parry or Swing it back). A tentacle may **grab** whoever stands in its marked circle and drag them to its beak: teammates, hit that tentacle to free them. A barrel that gets past its goalies, or a chip shot sent back into its face, **Stuns** it ("STUNNED!", stars over its head): its head flops onto the deck and every strike does full damage, so run in. It also **heaves** one rail down, tilting the deck so everyone slides toward the sea (stand on the high side together to weigh it back; while it leans, **waves** wash over the low side), and spits an **ink blob** ("the rough") that arcs onto a marked circle: the splat knocks you away, and the toxic puddle slows you and drains your Balance. Below 60% it plays the **back nine**: the cargo comes loose and its tee shots come faster. Below 30% it is outraged: shorter practice swings, two clubs at once, crabs in pairs and fans of barrels. Its tentacles slither along the hull between grip spots, and its Taunts are written on a scorecard. Tunables: the `OCTOPUS_*` and `JUNK_*` constants in `rules.gd`.

The third is **Lady Lung, the Pearl Dragon**, a long, vain and playful cloud dragon circling high over **the Sea of Clouds**, a round floor of packed cloud with a few **drifting clouds** you can step onto and ride. She wants her **Pearl**, which you strike like the Gong Golf ball. Wherever a strike leaves it, she Telegraphs a **dive** at it (its landing lane glows on the floor) and dives, hitting anyone in the lane. In the open she grabs it and flies off with it; **golf it into her target hole** (one of the little cloud vortexes all round just inside the rim, like golf holes; she picks a new one each time she rises, and any other hole spits the Pearl back out) and she dives for it, misses, overshoots and **crashes**, her body lying across the void as a **bridge** you can run along to her **head**, out past the rim: strikes there do full damage, and her two **whiskers** are Parts (one broken makes her dives wider but slower; both make her let go of the Pearl sooner). When her body glows and ripples from tail to head she is about to lift off: get off, or fall. Leave the Pearl alone too long and she swoops and takes it anyway. Holding it, she hovers at the rim firing slow **Pearl bolts** (Parry one back into her, or Bat it with a charged Swing) until strikes on her claw shake it loose; she also sweeps her **tail** through a marked arc, sending a **Cloud wave** rolling across the whole floor (Dodge into it, or stand on a drifting cloud), **Streaks** edge to edge through a fighter she marks (step or Dodge out of each crimson lane), and **puffs** drifting clouds away with you on them. Little **Thunder imps** ride the drifting clouds, throwing slow lightning orbs: walk out (or reach from the rim) and knock them off, or Parry an orb home. Below 30% she Rages: two dives per landing, bolts in threes, fire clouds and two Cloud waves behind her tail, four-pass Streaks. Her health follows the team still fighting. Tunables: the `DRAGON_*` and `CLOUD_SEA_*` constants in `rules.gd`.

The fourth is **the Marionette Nian**, the New Year beast rebuilt as a giant brass-and-lacquer puppet on **the Shadow Puppet Stage**, a round wooden arena in the night sky with a huge back-lit paper screen along the back. Five green cables run from its legs and head up into the sky: someone up there is working it. Every attack shows first as **its shadow on the paper screen**, striking the pose a beat before the puppet does: a claw **swipe** with a front leg, a **stomp** with a hind leg (a small Quake ring rolls out), a **horn charge** along a marked lane, or a spinning **puppet dance** (back off). Like the Nian of legend it fears loud noise: **golf a firecracker** into it (a Swing, projectile or Signature knocks a bundle flying) and it **flinches**, a few seconds in which every strike does full damage. Its five strings are **Parts**: strike a limb to hurt its string; a cut string kills that limb's attack and the limb flops limp. A struck string fights back: its limb twitches, then **jerks** at whoever stands by it, so strike and step off, Dodge, or Parry it back into the string. Cut all five and it collapses, whatever its health. Below 30%, or with two strings left, its strings are yanked harder: shorter shadows, firecrackers more often, and loose cables lash down from the sky across marked lanes. Tunables: the `NIAN_*` and `PUPPET_*` constants in `rules.gd`.

The last is **LAO-9000, the Giant AI**, a giant computer at the back of the wider Jade Server Shrine. It opens with a short speech (press Swing or Parry to skip it; everyone has to), then fires **Patterns** borrowed from shoot-'em-ups, toned down for a brawler: fans and spirals of glowing glyphs, `rm -rf` volleys at one fighter, scan-line lasers with a gap to slip through, a wall of scrolling output with safe lanes, a turning loading bar. Each is **telegraphed** first: the command types out above it, and aim lines, gaps and safe lanes show on the floor. Its shots knock you about and drain Balance, and a Dodge passes through them. A **Parry sends a shot back into it**, which always hurts it. Its signature **Lock-on** fires a homing `>_` at every fighter at once: Parry yours. After a big Pattern it **Overheats** (blue screen) and strikes do full damage. Three phases as its health drops, each opening with a short Interlude in which it types a **Taunt**; it taunts you at other moments too (a Ring-out, a Lock-on landing or coming back, its Overheat and Reboot). It is a towering **wall of screens** with its face spread across the middle ones. Smash its **Parts** (side screens, cooling fans, antenna) to change how it fights; a charged Swing **bats** a plain glyph back at it; stand on one of its **plugs** holding Parry to pull it, and pull two close together to cut its **power**. Phase 2 deletes outer floor tiles and pops up **ads** (strike the [X]); phase 3 raises **firewalls** and adds **Ctrl+Z**, which snaps everyone back a second. Below 10% it panics on a 15 s countdown: finish it, or it restores from backup. Tunables: the `AI_*` constants in `rules.gd` (ADR 0015, ADR 0016).

Select **Golf-Fu** to race across nine holes (Bamboo Bend, Lantern Banks, Jade Pavilion, Thunder Drums, Bell Temple, River Festival, Dragon Spine, Waterfall Run and Cloud Stair) solo or with up to four golfers. Everyone tees off together and plays their own ball. Use Swings, Signatures, Flash Cuts, and projectiles to move your ball or knock rivals off the course; hits on fighters land much harder here than in a fight. Sand slows shots, bumpers and rails redirect balls, and a hard shot rolls across the cup. Risers come up out of the fairway on a cycle (their seam glows just before) and fling a ball resting on them; Sliders roll back and forth across the fairway and shove anything in their way. Every hole winds like real minigolf, climbing and dropping: a ball slows uphill and rolls back if it stops on a slope, speeds up downhill and flies off kickers, and slopes nudge fighters downhill too; between a hole's legs is the void, and the rails curve round every bend. Each hole has its own gimmicks: the wooden-dummy gauntlet, the gong gate bridge and trap lanterns, lacquer, sticky rice and the giant abacus, taiko drums that throw balls and fighters, the carry stair and the turning courtyard, the tide, dragon boats and the moving cup, the dragon mouth and the crumbling dragon's back, the pachinko board and water wheels, and the windy Plank and the see-saw bridge of Cloud Stair, the finale. Fighters can be knocked over the rails; a golfer rung out comes back where it went off. A ball that rolls off a stretch without a rail, or into a pond, is a Dunk: it is back where it was last struck from a moment later. In the Room, pick the full course or one hole alone; `-- --mode golf_fu --hole ID` plays one hole (a Golf-Fu course id, such as `cloud_stair`, or `course` for the full course; a test hole such as `proving_ground` only when the hosting game or server runs with `--test-holes`). Tap Swing for a gentler putt. Win the most holes to take the course.

**Tutorial** (main menu) takes you straight to the courtyard as Tig-Hu. Master Bao guides you through movement, Combos, charged attacks, Signatures, Dodges, Parries and Recovery; after the lessons you can keep practising or leave through the match menu. In **Training**, select **Parries everything** to rally projectiles with Bao.

Settings (audio buses, window, quality, camera shake, flashing, hit-stop, combo counter, name) live in `user://settings.cfg`. Client flags: `--connect HOST[:PORT]` (straight to the Play menu), `--name`, `--port N` (host on, and join, port N), `--local-port N` (the quick match's port, 7787), `--settings PATH`, `--window-size WxH`, `--quick-match N`, `--mode M` (the Room's match mode on entering it, such as `boss_rush`), `--boss B` (Boss Rush's Boss, `ladder`, `boar`, `octopus`, `dragon`, `nian` or `ai`), `--rung N` (the Ladder's starting Rung, from 1), `--training MODE` (straight into Training, the dummy `still`, `swings`, `strong`, `cuts` or `fights`), and for screenshots `--ui-tour DIR`, `--shot-pause DIR`, `--shot-rematch DIR`, `--menu-screenshot DIR`, `--lobby-screenshot DIR`.

Each fighter plays as its archetype, plus one small trait and its own signature move. The numbers are in `ANIMALS` and `SIGNATURES` in `scripts/shared/rules.gd`.

| Fighter | Name | Archetype | Club | Trait | Signature |
|---|---|---|---|---|---|
| Panda | Master Bao | Heavy | Bamboo cane | Longer parry window | Dumpling Avalanche: curls up and rolls where you aim, growing; fighters it hits stick to the ball until it bounces and flings them |
| Bear | Captain Salmon | Heavy | Frozen salmon | Fully charged swings drain more balance | Catch of the Day: casts a fishing line, hooks the first fighter it reaches, reels them in and slaps them with the salmon |
| Rhino | Iron Horn | Heavy | Stone pillar | Hardest to shove in sumo contact | Iron Wall Charge: an unsteerable charge that plows through everyone in the way, ending in a stomp all round |
| Elephant | Lao Heffalump | Heavy | Palm frond | Longest reach, slowest charge | Monsoon Trumpet: a cone blast, a flying music note and a long slippery rain trail |
| Tiger | Tig-Hu | Medium | Golf driver | None: the baseline fighter | Bounce Bounce Pounce: three steerable bounces (E, then aim); each landing strikes all round, the last one biggest |
| Monkey | Xiao Wukong | Medium | Bo staff | Wider swing arc | Hair Clone: vanishes for 1.3 s, leaving a decoy that pops if hit; when it reappears (or E again) the decoy spins all round; Swing while vanished reappears with a long staff strike |
| Crane | Lady Lotus | Medium | Fishing rod | Longer dodge | Lotus Dance: 2 s spinning on one leg, unmovable; whoever strikes it is spun round and flung |
| Kangaroo | Roo-Roo | Medium | Cricket bat | Knocks fighters lower and flatter | Pouch Punch: big boxing gloves pop out, an armored 4 m bound along the aim, then a three-jab flurry stepping in and a double kick that launches |
| Rabbit | Jade Rabbit | Light | Guitar | Shortest dodge cooldown | Power Chord: burrows (untouchable, moving), pops up striking, then slams a chord whose three sound pulses push ever further |
| Mouse | Xiao Shu | Light | Chopstick | Fastest charge | Cheesy Scurry: 2 s of speed, slipping through fighters, leaving a cheese puddle that slows opponents |
| Frog | Lily-Za | Light | Ping-pong paddle | Stops sliding sooner after knockback | Ping-Pong Smash: the tongue pulls the first fighter in a lane in, then the paddle smacks them back out along the line |
| Duck | Auntie Yaya | Light | Umbrella | Takes less knockback while charging | Umbrella Glide: a long steerable glide that also works mid-knockback (it can save her from a Ring-out), landing with a scolding umbrella whack |
| Unicorn (secret) | Princess Sparkle | Medium | Her horn (she holds no club) | Prance: walks about 15% faster | Horn Beam: rears up, then a rainbow beam from her horn pushes everyone in it steadily away for about 1 s; she can steer it a little |

Princess Sparkle is hidden: in fighter select type `eternalflame`, or press Up Up Down Down Left Right Left Right on a gamepad's d-pad, to unlock her until the game quits. Bots never pick her, but anyone who unlocked her can bring her into any Room.

| Control | Action |
|---|---|
| WASD | Move |
| Hold Shift or click the left stick | Sprint |
| Hold left mouse, release | Charge a Swing, then hit toward the cursor. Release inside the halfway mark to fire your fighter's projectile. Fully charged, it becomes a spin that hits all round with longer reach |
| Space | Dodge (a short roll that avoids hits) |
| Space while holding a full charge | Flash Cut: a slicing dash along the aim, untouchable while it dashes; slices everyone it passes through sideways |
| Ctrl or right mouse (tap) | Parry: tap just before a swing or signature strike lands to knock the attacker back. A miss leaves you open for a moment. In Gongball right click is the trap and dribble button instead (Parry is Ctrl there) |
| Right mouse in Gongball | Tap as the ball reaches you to trap it (or head it); hold to dribble a slow ball at your feet, walking a little slower. Gamepad: left trigger (Parry is B there) |
| E, Q or middle mouse | Signature: your animal's special move, then a cooldown (shown at the bottom of the screen) |

Twists, random happenings mid-round, are on by default: falling coconuts, a panicked little Nian dragging a popping firecracker string across the arena, an earthquake that throws everyone about the Arena, a golden peach that restores balance and your signature, and a gong that makes every hit harder. Untick them in the Room to play without. With them on, **Mayhem mode** runs every Twist in turn, a new one every 10 seconds.

## Run a dedicated server

Optional: a dedicated server hosts any number of Rooms, joined with an address and a code. Locally:

```sh
godot --headless --path . -- --server --port 7777
```

In Docker (for the VPS):

```sh
docker build -t leapingtiger-server .
docker run -d --restart unless-stopped -p 7777:7777/udp leapingtiger-server
```

The server uses UDP port 7777, so open it in the VPS firewall. Any small Linux VPS (1 vCPU, 512 MB) is enough.

### Playtest log and balance report

The host (the dedicated server, or the game of the player who hosts) appends one JSON line per finished round to a playtest log: the arena, round length, sudden death, and for each fighter its animal, whether it won, when it rang out and its hits landed and taken. After a playtest evening, summarise the log to see which fighters win more or less than their fair share:

```sh
python3 tools/balance_report.py playtest_log.jsonl
```

The log goes to `user://playtest_log.jsonl`: `~/Library/Application Support/Godot/app_userdata/Leaping Tiger/` on a Mac and `~/.local/share/godot/app_userdata/Leaping Tiger/` on Linux. Start the server with `--playtest-log PATH` to write it somewhere else, or `--playtest-log off` to turn it off. In Docker, keep the log across restarts with a volume: add `-v leapingtiger-logs:/home/tiger/.local/share/godot` to `docker run`.

Run a repeatable Bot balance pass across the roster and Arenas with `python3 tools/balance_sim.py --reps 1 --ffa 144 --stocks 3 --golf 3 --seed 41`. Add `--twists` to include Twists in the Stock rounds.

## Release

`tools/release/build.sh` exports the macOS, Windows and Linux games and a headless Linux server into `build/release/<version>/` (the version is `config/version` in `project.godot`, shown in the main menu), and `tools/release/itch_push.sh` uploads them to itch.io. The steps and the itch.io page text are in [docs/release.md](docs/release.md).

## Generated voices and art (OpenRouter)

The spoken lines, the Arena splashes, the promo art and concept art come from models on OpenRouter ([ADR 0017](docs/adr/0017-voice-acting-through-openrouter.md)). Every result is cached and committed, so rendering needs no key. To fetch something new, put the key in `.env` at the repo root, which git ignores:

```sh
cp .env.example .env      # then fill in OPENROUTER_API_KEY=
python3 tools/audio/make_voice.py NAME                                  # a voice line (docs/audio.md)
python3 tools/art/make_images.py NAME                                   # menu and promo art
python3 tools/art/make_concepts.py "a pangolin Fighter with a folding-fan Club"   # concept options, before building anything new
python3 tools/art/make_images.py --list-3d                              # any OpenRouter model that outputs 3D meshes
```

An `OPENROUTER_API_KEY` in the environment wins over `.env`; `tools/openrouter_env.py` finds the key for every script.

## Test

```sh
godot --headless --import                                    # once, and after adding a class_name script
godot --headless --path . --script res://tests/test_rules.gd # rule tests
tests/smoke.sh                                               # over real ENet: a dedicated server + 2 bots, then a hosting bot + a joining bot; every game must also quit with exit code 0
```

## Debug options

The client takes these options after a `--` on the Godot command line:

- `--connect HOST`
- `--port N`
- `--name NAME`
- `--bot` plays by itself. Use it with `--host [--wait N]` (hosts a Room in its own game), `--join-host` (joins the host at `--connect`), `--create [--wait N]` or `--join CODE` (a Room on the dedicated server at `--connect`), plus `--animal NAME` (a key of `ANIMALS` in `rules.gd`). A hosting or creating bot also takes `--arena ID` (an id from `ARENAS` in `rules.gd`).
- `--quit-after-match`
- `--speed N` speeds up time; set it the same on the server and every client.
- `--screenshot DIR` saves frames 2s, 6s and 12s into a match.

## Layout

```
scripts/shared/   rules every machine runs: Rules (tunables), MatchSim, RoundSim, Fighter, InputFrame,
                  and rollback: RollbackSession, SimState (save/restore, checksums)
scripts/server/   hosting: Server (Rooms), Room (lobby, the host's input relay and checks)
scripts/client/   menu, lobby, 3D view
scripts/shared/hazards/      one file per arena hazard (Hazard subclasses)
scripts/client/arena_views/  one file per arena look (ArenaView subclasses)
tests/hazards/               one test file per arena hazard
scripts/shared/boss.gd       the Boss base class (Boss Rush, ADR 0014); bosses/ one file per Boss
scripts/client/boss_view.gd  how a Boss looks; boss_hud.gd its health bar and the team Stock pool
tests/boss/                  Boss Rush and Boss tests
scripts/net/      the Net autoload (the API below, every RPC) and ClientLink (a joined player's side)
tests/net/        rollback tests: determinism, save/restore, lagged peers, cost
tests/            rule tests and the end-to-end smoke test
```

## How the netcode works (ADR 0011)

- Every player's game simulates the whole Match (`MatchSim`) at 30 ticks a second from everyone's inputs: one packed int per fighter per tick.
- One player's game (or a dedicated server) is the Host: everyone sends their inputs to it and it relays them to all, keeps the clock and decides an input that comes too late (a repeat of the last one).
- Your input is simulated 1 tick after you press (up to 3 on a long round trip). Inputs that haven't arrived yet are guessed (a repeat of the last one); when the real one differs, the game goes back to that tick and plays forward again (rollback, at most 8 ticks).
- Every second each player's game sends the Host a checksum of its state; a game that differs gets the Host's state.
- Sounds and effects play once even when a tick is played again; Ring-outs and results show once confirmed.

### The hosting API (for menus)

All in the `Net` autoload (`scripts/net/net.gd`):

| Call | Does |
|---|---|
| `Net.host_match({"name", "animal", "port"})` | Hosts a Room in this game (ENet server for up to 3 others); you join it at once |
| `Net.join_match(text, {"name", "animal", "port"})` | `text` is `"1.2.3.4"`, `"1.2.3.4:7777"` (a hosting player) or `"CODE@1.2.3.4"` (a Room on a dedicated server) |
| `Net.create_room_on(address, {"name", "animal"})` | A new Room on a dedicated server |
| `Net.leave()` | Leaves; if this game hosts, closes the Room for everyone |
| `Net.set_animal(a)`, `set_arena(id)`, `set_twists(on)`, `set_teams(on)`, `set_team(id, team)`, `add_bot()`, `remove_bot()`, `start_match()`, `end_match()` | Room settings, sent to the Host (`end_match`: Esc in a Match, ends it for the whole Room, no winner) |
| `Net.push_input(frame)` | Every physics tick during a Match: the player's `InputFrame` |
| `Net.session`, `Net.my_id`, `Net.is_host()`, `Net.room_code` | The running Match (`RollbackSession`; draw `session.snapshot(my_id)` once per tick), your fighter id |

Signals: `room_state_received(data)` (the Room: players, settings, phase), `match_started`, `error_received(text)`, `connected`, `disconnected(text)`.

All tuning numbers are in `scripts/shared/rules.gd`.

## License

MIT, for the code and all assets (art, models, music, sounds, voices). See `LICENSE`. Two exceptions keep their own licenses:

- the three fonts in `assets/fonts/` (Ma Shan Zheng, Nunito, Shojumaru): SIL Open Font License 1.1, in the `OFL.txt` beside each font;
- the agent skills copied from [awesome-gamedev-agent-skills](https://github.com/gamedev-skills/awesome-gamedev-agent-skills) in `.agents/skills/` (`game-feel`, `godot-animation`, `godot-gdscript`, `godot-gdscript-headless-testing`, `godot-multiplayer`; pinned in `skills-lock.json`): Apache License 2.0, in `.agents/skills/LICENSE-awesome-gamedev-agent-skills` with its `NOTICE-awesome-gamedev-agent-skills`. The `leaping-tiger-*` skills there are ours (MIT). These are development tools only; none of them is in the game.

The referee's and LAO-9000's voices are AI-generated (OpenAI gpt-audio, via OpenRouter; see `docs/audio.md`); everything else you hear is synthesised by the scripts in `tools/audio/`.
