# Player-hosted Matches with full rollback; the host relays inputs

For a public release we can't run a server for everyone, and hits that land a round trip after the swing feel worse the further a player is from the server. So a Match is now hosted by one of its players (or, still, a dedicated server), and every player simulates the whole Match itself from everyone's inputs, with rollback. This supersedes ADR 0002 (the dedicated server is now one way to host, not the only one) and ADR 0003 (we predict everything, not only the own fighter), and it changes the "server only" parts of ADRs 0004, 0005, 0006, 0008 and 0009, listed below.

## The model

- **One deterministic simulation.** `MatchSim` is a whole Match: its Rounds one after another, the arena of each (from the Match seed), the wins, the end. Every peer builds it from the same `match_start` message (seed, roster, settings) and steps it with the same inputs, so every peer computes the same Match. `RoundSim`, `Fighter`, the Hazards and Twists are unchanged; they now just run everywhere.
- **The host** (glossary: Host) is the `Room`: in the hosting player's own game (`Net.host_match`, in-process, no extra program) or in the dedicated server. It is the lobby and time authority and the star's centre: every player sends their inputs only to the host, and the host relays them to everyone (a NAT relay service can later sit in between and forward the same packets; room codes stay). The host also decides each input for good ("canonical"): a player's own input if it arrives within `Rules.NET_HOST_WAIT` ticks of the host's clock, otherwise a stand-in (a repeat of their last), which then counts for everyone, the late player too. So one bad connection never stalls the Match; it only makes that player's own fighter stutter.
- **Bots** are played by the host: `BotBrain` thinks on the host's simulation and its inputs are canonical at once and relayed like a player's (ADR 0006 otherwise holds).
- **Inputs** are one int per fighter per tick (`InputFrame.pack`: buttons, a byte per stick axis, a 12-bit aim angle). Every peer simulates the unpacked int, so a packet can't carry a float that one machine rounds differently, and any int is a valid input. A player who leaves gets "quit" inputs from the host, and `MatchSim` eliminates their fighter at the same tick on every peer.
- **Input delay, prediction, rollback.** An input is simulated `Rules.NET_INPUT_DELAY` (1) ticks after it is read, so it usually reaches the others in time; a joined player on a long round trip has it raised by itself toward `NET_INPUT_DELAY_MAX` (3), about half its round trip, so the others roll back less. Until a fighter's canonical input for a tick is in, `RollbackSession` predicts it: the player's own input on their own machine, a repeat of the last canonical input for everyone else. When a canonical input differs from what was simulated, the session restores the state saved at that tick (`SimState`) and simulates forward again. A peer predicts at most `NET_ROLLBACK_WINDOW` (8 ticks, 267 ms) past its confirmed tick and then waits; the client keeps its clock about level with the host's by running a tick less or more now and then.
- **Save and restore** (`SimState`) copy every script variable of every object reachable from `MatchSim`, generically, so new simulation state is saved without extra code, and give the same plain data the network uses for a resync (gzip of `var_to_bytes`, about 1 KB).
- **Desync detection.** Every `NET_CHECKSUM_EVERY` (30) confirmed ticks each peer sends the host a checksum of its state; one that differs from the host's gets the host's confirmed state and inputs (a resync, at most once a second) and carries on from there.
- **Effects under rollback.** The client draws the predicted state every tick as the old snapshot format (`MatchSim.snapshot`). Events (sounds, effects, banners) are shown once: a re-simulated event within 3 ticks of one already shown is the same one. Events that would be bad to show wrongly, Ring-outs, Round and Match results and a player leaving, are shown only once their tick is confirmed (a round trip later). Scores, the playtest log and the end of the Match come only from confirmed ticks on the host.

## What moved

- **ADR 0003, 0004, 0005, 0009**: strikes, knockback, Balance, Ring-outs, Twists, puddles and held fighters are simulated on every peer, not confirmed by a server. The `"pd"` puddle sync and the own-fighter input replay are gone: the puddles are in the simulation.
- **ADR 0006**: bots run on the host, as before on the server; the host relays their inputs.
- **ADR 0008**: every peer has the whole state, so a modified client could see where a vanished Monkey is. The drawing still hides it (each player's snapshot shows it on its decoy to opponents), and bots are still fooled. We accept the lost secrecy.
- **ADR 0002**: the dedicated server still works (`--server`; `Net.join_match("CODE@address")`) and is now a host with no player of its own. Snapshots and `InputQueue` are gone.

## Trade-offs against the authoritative server

We gain: hits, parries and knockbacks show at once instead of a round trip later; nobody needs a server; a Match plays the same for everyone near the host. We pay with:

- **Cheating is easier.** Every peer has the full state. Inputs are still the only thing a player sends, so they can't teleport or heal, but the host decides inputs and could favour itself.
- **Host advantage.** The host's own inputs are canonical at once and it never waits; others roll back more the further they are from it.
- **Determinism is now load-bearing.** The rules for simulation code: keep state in script variables of objects under `MatchSim` (no Nodes, Resources or Callables, no object held in two places); randomness only from a seeded `RandomNumberGenerator` kept in that state; no clock, no `randf()`, nothing one machine knows (settings, the screen, the client's own copies); iterate Dictionaries only when every peer builds them in the same order. `tests/net/test_rollback.gd` checks every arena and animal.
- **Floats.** Same build on the same platform gives the same results. Mixed platforms (macOS ARM against Windows x86, or different builds) may round differently and drift; checksums catch it within a second and a resync snaps the drifting peer back. We accept that rather than move the rules to fixed point.
- **CPU.** Re-simulating the window costs about 2 ms with four fighters (a tick about 0.11 ms, a save about 0.12 ms), well inside a frame at 30 ticks a second.
- **Range.** Up to 4 players (`Rules.MAX_PLAYERS`, the host's ENet server takes 3 peers). Round trips beyond about 250 ms to the host make players wait for inputs and get stand-ins.

## Considered Options

- **Keep the authoritative server**: needs a server we pay for and run for strangers, and hits wait a round trip.
- **Lockstep (no prediction)**: simplest, but everyone waits for the slowest input every tick.
- **Full mesh (peers send inputs to each other)**: less latency between two far players, but N² connections, harder NAT and no single time and lobby authority; the star also lets a relay slot in.
- **Per-object hand-written save/restore**: faster, but every new field risks a silent desync; the generic copy is fast enough.
