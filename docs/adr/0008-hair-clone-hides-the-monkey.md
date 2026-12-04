# The Hair Clone: the decoy is round state, and opponents are not told where the Monkey is

The Monkey's Signature, the Hair Clone (glossary), makes it vanish and leaves a decoy that can be struck and that spins when the Monkey reappears. It is a new Signature kind, `clone`, and follows ADR 0003 and 0004: vanishing, walking while vanished (at `speed_mult`) and reappearing run in `Fighter.step()`, so the owner predicts them, and the snapshot's fighter array needs no new field (the state is `SIGNATURE`, its clock `state_time`, and the press that reappears early comes from the input flags already there). Everything that touches other fighters is `RoundSim`'s, on the server:

- **The decoy is round state**, `RoundSim.clones` (owner id -> spot, facing, still standing), sent in the snapshot as `"cl"`. It is not a Fighter: it has no Balance, cannot be knocked back and is not in any fighter loop, so no existing rule has to learn to skip it. The strike paths (`_swing`, `_area`, `_pull`, `_dash_contacts`, `_flash_cut`, `_shockwave`) each make one call, `_hit_clones()`, which pops any opponent's decoy they reach (with the usual `is_ally` check, ADR 0006). Hazards and Twists do not pop it.
- **The vanished Monkey is untouchable** through `Fighter.is_untouchable()`, so swings, Signatures, Shockwaves, sumo shoves, hazard launches and Twists pass through it with no check of their own, like a burrowing Rabbit or a Flash Cut.
- **The decoy's spin** is a Signature strike from the decoy's spot (`RoundSim._clone_spin()`): all round at `range`, each fighter there struck once and knocked away from the decoy, then the Monkey's Shockwave (a golden swirl) from the same spot. To reuse `_area()`, `hazard.swept()` and `_shockwave()` unchanged, it borrows the Monkey's position and facing for the length of that one call and puts them back. A Parry catches it like any strike, and the turn-back lands on the Monkey, wherever it reappeared: the decoy is its own hair, and the glossary promises a parry turns a strike back on the attacker.
- **Reappearing early** is the Signature button again, after `min_time`. Swing, Dodge and Parry do nothing while vanished, so a mashed attack button cannot end the trick by accident, and the decoy spins at a moment the player picks.

## Hiding the Monkey from its opponents

Drawing the Monkey invisibly on opponents' screens alone would leave its true position in every snapshot, readable by a modified client or a `--bot` client. So the server does not send it: while a fighter is hidden, `Room.snapshot_for()` gives each player its own fighter list (`RoundSim.fighters_seen_by()`), in which the hidden fighter stands still on its decoy's spot, facing the decoy's way. Its own player (who predicts it anyway) and its teammates get the truth, and their clients draw it as a faint shimmering ghost. Server bots are fooled the same way: `BotBrain.think_in_sim()` sees a hidden opponent only as its decoy, and loses it once the decoy pops. A Twist aims coconuts at the decoy, not the Monkey.

What still leaks, accepted: the Monkey's state, clock, Balance and cooldowns (so a client knows it is hidden, which the vanish already shows); the "reappear" puff, which is sent only as it reappears; and a hazard that reacts to where fighters stand (a loose prop it bumps on its way, say) still reacts at the true spot. A per-player fighter list costs one extra `to_array()` pass per player per tick, only while someone is hidden.

## Considered Options

- **Render-only invisibility** (send the true position, hide the model): simplest, but any client could show the Monkey, and `--bot` clients would chase it, so the decoy would not fool them.
- **Drop the hidden fighter from opponents' snapshots**: their client would think it left the round (views freed, HUD rows gone).
- **The decoy as a second Fighter** (an id of its own): every rule, test and HUD row would have to know which fighters are real, and its strikes would need an owner for scoring and parries anyway.
- **Reappear on the attack button**: more natural to some, but the swing is what you mash while waiting, and a decoy that spins by accident is no trick.
