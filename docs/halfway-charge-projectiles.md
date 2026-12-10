# Halfway charge projectiles

Status **Implemented for all twelve fighters**

Release Swing near half charge to fire a projectile in the direction the fighter is aiming. Each fighter gets a projectile with its own look and sound. Think of a compact, Hadouken-style ranged shot with a readable wind-up.

The charge bar shows an 80 ms window centered on half charge. Outside the window, releases use the usual Swing. Full charge still offers a spin or Flash Cut.

Projectiles share speed, reach, and collision rules. Each fighter has their own casting animation, model, element effects, and sound treatment. Each Parry sends the projectile back 12% faster. Balance drain grows by 12% on each of the first four returns. The projectile can move the ball in Gong Golf.

## Projectile audio

Each confirmed cast plays its fighter’s dedicated cue on the SFX bus: a sharp release transient, the element’s body flying away, and a short tail that leaves room for the hit or Parry. Tiger’s Ember Slash rakes three claws into a flame “fwoomp” and crackling embers. Jade Rabbit stabs one palm-muted D power chord under a pinch-harmonic squeal. Captain Salmon’s River Breaker slaps the water, “bloops” and rushes off in a gurgling surge. See the [cast cue list](audio.md#projectile-casts) for the full roster.

