# Halfway charge projectiles

Status **Implemented for all twelve fighters**

Release Swing near half charge to fire a projectile in the direction the fighter is aiming. Each fighter gets a projectile with its own look and sound. Think of a compact, Hadouken-style ranged shot with a readable wind-up.

The charge bar shows an 80 ms window centered on half charge. Outside the window, releases use the usual Swing. Full charge still offers a spin or Flash Cut.

Projectiles share speed, reach, and collision rules. Each fighter has their own casting animation, model, element effects, and sound treatment. Each Parry sends the projectile back 12% faster. Balance drain grows by 12% on each of the first four returns. The projectile can move the ball in Gong Golf.

## Projectile audio

Each confirmed cast plays its fighter’s dedicated cue on the SFX bus. Tiger’s Ember Slash ignites with a rush of flame and ember crackle. Jade Rabbit strikes one muted D power chord. Captain Salmon launches a swimming salmon through a split wake with a tail slap, spray and bubbles. See the [cast cue list](audio.md#projectile-casts) for the full roster.
