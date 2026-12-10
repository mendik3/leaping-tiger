# A Boss's shots live in a fixed pool of packed arrays inside the Boss

LAO-9000, the Giant AI (Boss Rush's second Boss), fires Patterns of many slow shots at once (fans, spirals, volleys, a homing shot at every fighter) and sweeps (scan lines, a wall of output, a loading bar) across its arena. Under rollback (ADR 0011) every peer simulates them, saves and restores them every few ticks and hashes them into the checksum, so they must be deterministic and cheap to copy. ADR 0014 already makes a Boss round state; this decides how its bullets are kept.

## The decision

- **Shots are the Boss's state, not RoundSim's.** `AiBoss` owns them and moves them in `boss_step()`; what they do to fighters (`drain_balance`, `launch`, a Parry sending one back) happens there too, as for the boar's charge (ADR 0014). `Fighter.step()` knows nothing about them, and `RoundSim.projectiles` (fighters' own projectiles, few and rich Dictionaries) is left alone.
- **A fixed pool of `Rules.AI_SHOT_MAX` slots in packed arrays**: `shot_kind` (`PackedInt32Array`, `Shot.FREE` for an empty slot, `+ RETURNING` once Parried), `shot_pos`, `shot_vel` (`PackedVector2Array`), `shot_age` (`PackedFloat32Array`), `shot_who`, `shot_serial`. `SimState` copies a packed array as one value, so a save is a handful of array copies however many shots fly, the checksum hashes them directly, and a full pool simply does not fire the extra shot. Slots are always walked in index order and fighters in `RoundSim.fighters` order, so every peer resolves hits identically.
- **Sweeps are a short list of Dictionaries** (`AiBoss.sweeps`, at most three at once), each with its own `struck` set in insertion order, like the boar's.
- **Every choice comes from the Boss's seeded RNG** (`Boss.seed_with`); timings are ticks of `act_time`, never a clock.
- **Telegraph first.** Every Pattern has a Telegraph (`Act.TELEGRAPH`, and each sweep's `warn`) before any shot is fired or sweep is live; the snapshot carries it so every client shows it.
- **The snapshot** (`AiBoss.to_snapshot`) flattens the live shots into one `PackedFloat32Array` (serial, kind, position, velocity, who) and copies the sweeps without their `struck` sets; the client follows each shot by its serial between snapshots.
- **Taunts are the simulation's too.** Which line the AI says (at a phase Interlude, a Ring-out, its Lock-on, an Overheat...) comes from a second seeded RNG of its own, so what it says never changes which Patterns it fires; it hears a tick's Ring-outs and result through `Boss.after_step`. The `"ai_taunt"` event names the line and is shown only once confirmed (`RollbackSession.CONFIRMED_ONLY`), as it often gloats over a Ring-out; the snapshot carries the latest one so the Interlude's line is typed on its screen.
- **The opening speech holds the countdown** (`Boss.intro_time`, `RoundSim.countdown_time`). Skipping it is decided in the simulation from inputs (every human player pressing Swing or Parry, `RoundSim.skip_votes`), so every peer starts the fight on the same tick.

## Considered Options

- **Shots as entries in `RoundSim.projectiles`**: those are Dictionaries per shot with owner logic for fighters; dozens a tick would be costly to copy on every save, and fighters' projectiles would need Boss special cases.
- **Shots as their own objects** (one script object each): `SimState` would encode an object per shot per save, the most expensive form, and the tree would grow and shrink every tick.
- **A growing Array of shots**: removing from the middle reorders nothing but makes the state size vary; a fixed pool caps both the work per tick and the save size, which matters for rollback's resimulation.
- **The speech as a client-only cutscene**: peers would start the fight at different times; the countdown is simulation state, so its length must be too.
