# Twists live in the deterministic Match simulation

Twists (random happenings mid-round) are part of the Match simulation (`Twists`, under `RoundSim`), so under rollback (ADR 0011) every peer simulates them from the same seed and inputs, like the Hazards; nothing about them is decided by the host alone. Their randomness comes only from the `RandomNumberGenerator` in `Twists`, seeded from the Match seed, and all their state lives in its script variables, so `SimState` saves and restores it and `tests/net/test_rollback.gd` checks it on every arena. Twists are on by default, and the Room's switch for them (Wacko mode) turns them off. They are a trial: the playtest log records which Twists ran in each Round, and its seed, so we can judge them and replay a Round.

A Twist may now act through anything the simulation owns: hits, launches and Balance, and also a fighter's movement (wind, slippery rain), as long as its state lives in the simulation. The old ban on movement hooks existed only because a client predicted its own fighter against a server that ran Twists alone (ADR 0003); with every peer simulating everything, that reason is gone. Anything a Twist does to two fighters, or to a fighter from outside, still goes in `RoundSim` and `Twists`, not in `Fighter.step()`.

Supersedes the first version of this ADR, "Twists act only through server-side effects".
