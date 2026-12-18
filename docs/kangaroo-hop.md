# Roo-Roo's Pouch Punch: the hop-in rework

Decided with the user on 2026-12-18 in a game-designer session. For the `fighter-builder`. Put every number in `scripts/shared/rules.gd` (the `SIGNATURES["kangaroo"]` entry) and keep the sim deterministic (CLAUDE.md, ADR 0011).

## The problem

The Kangaroo is the weakest Fighter and nobody picks it. Pouch Punch is a three-jab flurry with 1.5 m reach and a 2.1 m double kick, plus a 3 m step-in, so it misses unless the Kangaroo is already in its target's face. Its trait ("knocks fighters lower and flatter", `knockback_lift: 0.4`) may also cost it Ring-outs, because flat knockbacks slide along the floor rather than carry fighters off the edge.

## The change

Pouch Punch now opens with a **bound**: a big kangaroo hop toward the aim, then the flurry when it lands.

1. **Crouch (Telegraph):** the Kangaroo sinks onto its tail and its gloves pop out of the pouch. It's short (start at about 0.2 s) but readable. The usual untouchable start-up still applies.
2. **Bound:** it hops about **4 m** (a starting point) straight along its aim, in a fixed direction. It can't be steered. **It has Armor through the whole bound**: a strike on it in mid-air drains its Balance but doesn't stop the hop. The only answers are to Dodge out of the landing spot or to Parry on landing.
3. **Landing and flurry:** it lands into the existing three jabs and the double kick. The flurry has **no Armor**, so a strike interrupts it as usual. A Parry on any blow turns it back and ends the move, as today.
4. **Final kick is stronger:** raise the double kick's power and lift enough that it can ring out a fighter near the edge at mid Balance. Start at about 1.3× power and 1.0 lift, and tune from there.

Because the hop has Armor, keep the cooldown at least 6.5 s and consider 7.5 s if the bot sim shows it's too safe.

## Interactions

- **Edges:** the bound can carry the Kangaroo off the Arena if aimed at the edge. That risk is intended, the same as a Flash Cut. Bots must not bound toward an edge (see the bot spec).
- **Teammates:** the jabs and the kick never hit a teammate, as today.
- **Gongball:** the bound carries the ball if the Kangaroo lands on it (it stays in the pouch, as its Gongball Signature does today). Check that the pocket-and-kick still works after the hop.
- **Bosses:** the hop is a strong way to reach a Boss's opening. Check that it can't skip a Boss's mechanics (crossing a Hazard gap that's meant to block, for example).
- **The trait:** keep "knocks lower and flatter" for now. Look at the trait again only if the Kangaroo is still behind in the balance sim after this change.

## Feel and look

- A coiled crouch, a big arcing hop with the tail trailing, and a thud on landing (a small hit-stop, light camera shake and a dust ring).
- Sound: a spring "boing" on take-off and a heavy landing thump before the jabs (`sound-effects-master`).
- Animation: crouch, airborne tuck and landing clips (`animator`), blending into the existing flurry.

## Tests a builder should write

- The bound covers about 4 m along the aim and ends in the first jab.
- A Swing that lands during the bound drains Balance but doesn't stop the hop. A Dodge clears the landing. A Parry on the first jab turns the move back.
- A strike during the flurry interrupts it.
- Rollback determinism covers the new movement (`tests/net/test_rollback.gd`).
- A bot balance pass before and after (`tools/balance_sim.py`): the Kangaroo's win share should move toward the average.

## Proposed glossary change

Pouch Punch: "big boxing gloves pop out of its pouch, it crouches and bounds about 4 m along its aim with Armor, then lands into a flurry of three quick jabs and a double kick that launches..." Replace the opening of the current entry with this.

## Open questions

- Does the bound go over low Hazards (a Hot Spring vent) or through them?
- Should a Kangaroo near the edge get an automatic short hop, or can it really bound itself out?
- A solid in the bound's path pushes the Kangaroo aside rather than stopping it. Keep that, or stop it dead?

## Decided since

- 2026-12-18: the bound **clears gaps** in the floor (Boss or Hazard holes); only landing in one makes it fall.
- 2026-12-18: after playing it, the user kept the flurry **without Armor** (only the bound has Armor).
