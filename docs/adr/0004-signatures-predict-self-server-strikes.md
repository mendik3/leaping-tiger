# Signature moves: the mover is predicted, the strike is the server's

Every animal gets a Signature, a whole new move on its own button with a cooldown. We add it beside the Trait instead of stretching the Trait, which stays a one- or two-number tweak. Signatures follow ADR 0003: the fighter's own part (dashing, leaping, burrowing, flapping, rooting) runs in `Fighter.step()` so the owner predicts it, and every effect on another fighter (strikes, pulls, shockwaves) runs in `RoundSim` on the server. To keep twelve moves cheap to build and balance, each signature is one of a few data-driven kinds (dash, leap, strike, stance, burrow, buff, flap) tuned in `Rules.SIGNATURES`. A parry catches a signature strike like a swing, so the parry stays the one universal answer.

## Considered Options

- **Signatures as stronger traits** (numbers only): too subtle to change how an animal plays.
- **A bespoke script per animal**: more freedom, but twelve sets of netcode and tests; kinds can still grow if one animal needs it.
