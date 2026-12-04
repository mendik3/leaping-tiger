# The Flash Cut: a full charge spent through the Dodge button

Every fighter gets a second use for a full charge: pressing Dodge while holding a fully charged Swing makes a Flash Cut, a straight slicing dash along the aim, instead of a spin. We put it on the Dodge button rather than a new button so the controls stay at four actions and the move reads as "charge, then go", and because it shares the Dodge's cooldown: after a Flash Cut (`Rules.FLASH_CUT_COOLDOWN`, longer than a dodge's) the fighter has no Dodge either, which is what it pays for the reach.

It follows ADR 0003 and 0004: the dash runs in `Fighter.step()` (two new states, `FLASH_CUT` and `FLASH_CUT_RECOVERY`, so prediction replays it and the snapshot needs no new field), and slicing other fighters is `RoundSim._flash_cut()` on the server, with the usual `is_ally` check (ADR 0006). The dash is untouchable through `Fighter.is_untouchable()`, so every existing path (swings, Signature reach, Shockwaves, sumo shoves, hazard launches, Twists) passes through it without its own check. The rules we chose:

- **A Parry catches it** like a swing: the glossary says a parry is the one universal answer to a strike, and a dash you can only dodge would be too safe. The cut stops at the parrying fighter and is thrown back along its path.
- **It stops dead at solids** (stalks, boulders), so it never tunnels; its speed keeps a tick's travel under the smallest stalk-plus-fighter radius.
- **It does not stop at the edge.** It goes exactly where it is aimed, like a Dodge or a dash Signature, so aiming it off the Arena rings its own fighter out. Stopping at the edge would make it a free, safe edge-guard.
- **It is weaker per target than a spin** (`FLASH_CUT_CHARGE`, `FLASH_CUT_DRAIN`) and knocks sideways off the line, not forward, but it can still Smash at zero balance.

Hazards learn about it from `RoundSim.flash_cuts` (the path each cutter dashed this tick) and `RoundSim.flash_cut_through(at, radius)`, so loose props can react to being dashed through without reading fighter speed.

## Considered Options

- **A fifth button**: clearer, but more to learn for a party game, and it would not tie the move to the charge.
- **Release-direction gestures** (swing released while moving fast): too easy to trigger by accident.
- **Only the parry or only a dodge as the answer**: a dodge already beats it (the dodging fighter is not sliced, and can be sliced later in the same cut only if it is still in the way once its roll ends).
