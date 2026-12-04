# Recovery: an air dash on the Dodge button, and the Ring-out waits for it

A fighter in Knockback can press Dodge (after `Rules.RECOVERY_HITSTUN`) for a Recovery: one air dash toward the move stick that can carry it back from a Ring-out, like a recovery in Smash Bros. As with the Flash Cut (ADR 0007) it goes on the Dodge button rather than a fifth one, and shares the Dodge's cooldown. It runs in `Fighter.step()` (ADR 0003: the fighter predicts its own Recovery), stays in the `KNOCKBACK` state (no new state), and adds one synced field, `recovery_time`, at the end of the fighter array (index 20; older arrays load as "ready").

The trade-offs we chose:

- **A Ring-out now waits until the fighter is below `RECOVERY_MIN_Y`** (a little under the rim), but only while it still has a Recovery in hand. Before, leaving the Arena in Knockback was a Ring-out the moment the fighter touched y = 0 off the edge, and `FALLING` stays terminal: we did not make `FALLING` reversible, because a Ring-out is reported (events, referee, the splat gag, the draw window) the tick it starts. Instead the Knockback carries on a moment below the rim, still in the Round and still hittable. A fighter coming back over the Arena from below the rim climbs onto it (snaps to the floor). A fighter with no Recovery left (used, Smashed, or the Dodge cooling down) falls at once, as before; so does one that walks or dodges off the edge, since a Recovery is only for Knockback.
- **It keeps part of the launch** (`RECOVERY_KEEP` of the horizontal speed, plus `RECOVERY_SPEED` toward the stick) instead of replacing it outright, so a hard hit at low Balance still carries the fighter off. Replacing it entirely saved fighters from almost any hit.
- **A Smash disables it** until the fighter lands (`recovery_time = RECOVERY_SPENT`, set in `apply_hit`): a Smash still means the fighter is gone.
- **It is not untouchable**: an opponent at the edge can hit a recovering fighter again (edge-guarding), and that second Knockback gets no second Recovery.
- **Lights get a stronger dash** (`RECOVERY_ARCHETYPE_MULT`), because they fly furthest.
- **Auntie Yaya's Umbrella Glide does not use up her Recovery**: both are allowed in one flight, in either order (the Glide has its own long cooldown).

## Considered Options

- **Letting `FALLING` turn back into `KNOCKBACK`**: it would have meant taking a Ring-out back after the server had announced it.
- **A free recovery with no cooldown cost**: too safe; sharing the Dodge's cooldown means a fighter that dodged just before the hit has none.
