# The Marionette Nian: build spec

Rung 4 of the Boss Rush ladder (`docs/boss-ladder.md`, read it first for the shared contracts). Decided with the user on 2026-12-11. Boss id `nian`, arena id `puppet_stage`. The names are working names.

## Who it is

- The **Nian**, the New Year beast of Chinese folklore (a lion-like head with a single horn, a big grin, a shaggy mane), rebuilt as a **giant brass-and-lacquer marionette**. Its joints are hinges, with visible rivets and painted lacquer panels.
- **Green cables** run from its limbs and head up into the sky, out of sight: LAO-9000 is working it. This is where the AI story shows itself plainly.
- **Personality: a silent, jerky puppet.** It moves in stiff, snapping poses like a puppet whose strings are yanked. It's eerie and comic: when a string is cut, the limb flops comically. It makes no voice, only creaks, clacks and string twangs.
- Like the Nian of legend, it **fears loud noise**.

## The arena: Shadow Puppet Stage (`puppet_stage`)

- A giant shadow-puppet theatre floating in the night sky: a round wooden stage (radius about 16) with a huge back-lit paper screen along the back.
- **The shadow Telegraph:** every attack first shows on the paper screen as the Nian's shadow striking the pose, a beat before the puppet does it. Read the shadow, dodge the puppet.
- **Firecrackers:** bundles of firecrackers appear on the floor at deterministic spots and times (seeded RNG in sim state). A Swing, projectile or Signature golfs a bundle, which flies like the Gongball's ball and goes off where it lands or on hitting the Nian. A burst near the Nian makes it **flinch**: a few seconds of opening in which every strike does full damage. A burst also shoves nearby fighters (a Shockwave, not a strike).
- **Crumbling rim:** stage boards drop away at 2/3 and 1/3 of its health.

## The strings (Parts)

- Five strings: two front legs, two hind legs and the head. Each is a **Part** (like the AI's): it takes strikes in full whenever it's within reach (the strings come down to the limb, so a fighter near the limb can hit its string).
- **Cutting a string kills that limb's attack:** front legs mean no claw swipe on that side, hind legs no stomp on that side, the head no horn charge. The limb flops limp and the Nian drags it. It's a rehearsal for the AI's Parts.
- Cut strings stay cut (no re-stringing).
- **All five cut:** it collapses in a heap and is Defeated, whatever its health. Health damage (from flinches) and string cuts are two routes to the same end, and the team can mix them.

## Moves

- **Claw swipe** (front legs): a jerky slap across a marked arc.
- **Stomp** (hind legs): it rears and stamps, a short Quake ring like the boar's Ground Pound but smaller.
- **Horn charge** (head): it lowers its horn and is yanked straight across the stage along a Telegraphed lane.
- **Puppet dance:** it jerks into a spinning dance, sweeping limbs all around it. Back off, or get it to flinch first.
- **Cable lash** (from its Rage on): a loose green cable whips down from the sky across a marked lane (from the AI, not the puppet).
- **Rage** (below 30% health, or with 2 strings left): its strings are yanked harder, so its moves come faster with shorter shadow Telegraphs, cable lashes join in, and firecrackers come more often (the AI is losing its grip).

## The handover to LAO-9000

On its defeat the puppet collapses, the strings go slack and fall, and a **huge green eye** opens in the clouds above the stage. It looks at the team and types one line in LAO-9000's terminal style, e.g. `> puppet.exe has stopped responding. fine. come up.` The ladder then moves to the AI. The `boss-builder` adds the event `nian_eye` and its Taunt text, and the client draws the eye.

## Boss ↔ arena interface

- The arena owns the paper screen and the firecracker spawns and flight (as the Gongball's ball). The Boss reads bursts near it to flinch.
- The Boss exposes its next pose and the time until it strikes, so the client can draw the shadow on the screen ahead of it.

## The model (`modeler`)

- `assets/bosses/nian.glb`: a marionette Nian, red and gold lacquer panels on brass, a big painted grin, one horn, a shaggy mane of red tassels, and visible hinge joints. It has a rig with nodes per limb (`leg_fl`, `leg_fr`, `leg_hl`, `leg_hr`, `head`) and a **string attach point** on each (`string_fl` … `string_head`), so the client can draw the green cables up to the sky and drop them when cut.
- Clips: `Idle` (dangling, swaying), `Swipe_L`, `Swipe_R`, `Stomp_L`, `Stomp_R`, `HornCharge`, `Dance`, `Flinch`, `LimbLimp_<limb>` (or an additive flop per limb), `Rage`, `Collapse`.
- Arena pieces in `assets/arenas/puppet_stage/`: the stage, the paper screen frame, a firecracker bundle Prop, and the green eye.
- Readable from the top-down camera: the green strings must read clearly against the night sky and the stage.

## Sounds (`sound-effects-master`)

| File | Event | What it is |
|---|---|---|
| `nian_creak.wav` | `nian_pose` | A wooden and brass joint creak with a string twang, for every pose snap |
| `nian_swipe.wav` | `nian_swipe` | A clattery whoosh |
| `nian_stomp.wav` | `nian_stomp` | A wooden-stage boom, rattling rivets |
| `nian_horn_charge.wav` | `nian_horn_charge` | Strings zinging taut, a rushing clatter |
| `nian_dance.wav` | `nian_dance` | A spinning rattle, like a clockwork top |
| `nian_string_cut.wav` | `nian_string_cut` | A big taut snap (a guitar string snapping), then a limp wooden clonk |
| `nian_flinch.wav` | `nian_flinch` | A startled clatter, all its joints rattling |
| `firecracker_light.wav` | `firecracker_hit` | A golf "tok" on a paper bundle, a fuse fizz |
| `firecracker_burst.wav` | `firecracker_burst` | A string of cracker pops, cartoon-loud, festive |
| `nian_cable_lash.wav` | `nian_cable_lash` | An electric whip crack with a digital buzz (AI flavour) |
| `nian_collapse.wav` | `nian_collapse` | A long wooden clatter heap, strings going slack |
| `nian_eye.wav` | `nian_eye` | A deep digital swell and the AI's terminal chime (from the `ai_*` kit) |

## Music (`music-composer`)

`boss_nian` and `boss_nian_sd` (Rage layer). Its feel: a shadow-puppet theatre band (clappers, a woodblock, a jinghu fiddle, a suona) turned uncanny, as if a music box is winding wrong, with the chip voice slowly creeping in and taking over the melody, foreshadowing LAO-9000. The Rage layer has firecracker-like snare rolls, and the chip voice has fully hijacked the band (quote the AI's motif).

## Bots

Bots should golf firecrackers at the Nian, hit strings when near a limb, and back off from a dance.
