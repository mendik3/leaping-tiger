# Halfway charge projectiles

Status **Implemented for all twelve fighters**

Release Swing near half charge to fire a projectile in the direction the fighter is aiming. Each fighter gets a projectile with its own look and sound. Think of a compact, Hadouken-style ranged shot with a readable wind-up.

The charge bar shows an 80 ms window centered on half charge. Outside the window, releases use the usual Swing. Full charge still offers a spin or Flash Cut.

Projectiles share speed, reach, and collision rules. Each fighter has their own casting animation, model, element effects, and sound treatment. Each Parry sends the projectile back 12% faster. Balance drain grows by 12% on each of the first four returns. The projectile can move the ball in Gong Golf.

## Projectile audio

The dedicated audio pass is pending. The game currently uses existing effects for projectile casts. Have Astra design a distinct cue for each of the twelve fighters using the game's [musical brief](audio.md#musical-brief) and existing audio tools. Give Tiger's fire slash a flame sound and Jade Rabbit's shot a guitar power chord. Match the rest to each fighter's character and projectile element, and balance them alongside swings, hits, and Parries.
