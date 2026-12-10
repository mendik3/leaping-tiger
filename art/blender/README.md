# Fighter models in Blender

Scripted, reproducible Blender builds of the Fighters and their Clubs. Nothing is
modelled by hand: each fighter is a Python script, so a change is a diff and a
rebuild gives the same model every time. The game builds every Fighter from
these by default (FighterGlb). The code models (`client.gd` `build_fighter_model`)
stay as the fallback: an animal whose .glb is missing or fails to load gets its
code model, and `--model-variant <animal>:code` (or `all:code`) asks for it.

```
art/blender/
  tiger_kit.py          shared kit: Godot-space helpers, blobs, cloth shells, AO bake, export, review renders
  build_fighter.py     the runner: builds every variant, saves .blend, exports .glb + .rig.json, renders
  review_sheet.py      composes labelled review sheets (PNG) from renders, headless
  fighters/<animal>.py one script per Fighter: its parts, variants and Club
  unicorn_review.py    Princess Sparkle (four legs, the horn is her Club): her renders and the keyed trot
  projectile_review.py renders halfway-charge projectiles exported by tools/projectile_export.gd
  <animal>_<variant>.blend   the saved sources (generated; rebuild rather than edit)
assets/fighters/
  <animal>.glb, <animal>_<variant>.glb   the body (first variant has no suffix)
  <animal>[_<variant>].rig.json          face anchors, wiggles, fur materials, head top, tri count
  <animal>_club.glb                      a stand-in Club
  parts/<animal>_club.glb                the detailed Club (art/blender/parts/), preferred when present
scripts/client/fighter_glb.gd            the loader (FighterGlb)
```

## Build and look

```sh
blender -b --python art/blender/build_fighter.py -- panda                      # all variants, export
blender -b --python art/blender/build_fighter.py -- panda --variants gi --render /tmp/r   # + EEVEE renders
godot --headless --path . --import                                           # after a new .glb
godot --headless --path . -s res://tools/model_probe.gd -- panda blender     # rig, pivots, tris, club length
godot --headless --path . -s res://tools/roster_probe.gd                     # every animal: code vs Blender parity, tris, surfaces
godot --headless --path . -s res://tools/roster_export.gd -- /tmp/rv && \
  blender -b --python art/blender/review_render.py -- /tmp/rv/manifest.json  # roster review sheets, headless
godot --path . -- --model-variant panda:blender_gi                           # play with another variant
```

`--model-variant` takes a comma list (`panda:blender_gi,bear:code`, or
`all:code`) and works in every mode that builds fighters: matches, the
fighter select, `--anim-gallery`, `--select-gallery`, trailers, `--model-review`.

## Modelling the next fighter

1. Read the code model first: its `_build_<animal>` in `client.gd`, its
   `FighterDetail.<animal>`, and what `fighter_anim.gd`, `fighter_motion.gd`,
   `showcase_pose.gd` and `fighter_face.gd` do with it (search for the animal).
   Capture the "before" (`--model-review`, see below).
2. Copy `fighters/panda.py` to `fighters/<animal>.py`. Keep `ANIMAL`,
   `VARIANTS`, `build(variant)` returning `(body_root, rig_dict)` and
   `build_club()` returning `(club_root, {"reach": ...})`.
3. **Same rig as the code model.** Every pivot the code model registers with
   `_rig` / `_legs` / `_arms` / `_wiggle` gets an empty of the same name
   (`arm_l`, `arm_r`, `leg_l`, `leg_r`, `trunk`, `wing_l`, `feet`, `foot_l`,
   `glove_l`, `mound`, `wiggle_*` ...) at the same position, **never rotated**
   (animation turns pivots from their rest pose). Copy the positions from the
   code (e.g. `arm_frame()` in panda.py re-derives `_arms`). Hidden-at-rest rig
   parts (`rig_hidden`): add `"hidden": [...]` to the rig json and handle them
   in FighterGlb if you need it (not used yet).
4. **Same frame.** Write every position in Godot space: metres, +Y up, front is
   -Z, the fighter's right is +X. The kit converts. Radius, height and reach come
   from Rules (`archetype` radius, `h = 1.4 + r * 1.2`, reach x trait mod).
   The Club lies along -Z from about z = +0.06 to exactly `-reach`.
5. **Materials** (`K.mat(name, hex)`): one Principled BSDF per colour, one per
   mesh object (`K.split_by_material` after `K.paint`). Names matter:
   * `sash`, `sash_dark` are recoloured to the player's slot colour. The slot
     colour goes on the sash only (and the name tag), never on the animal.
   * names listed in the rig json `"fur"` flush red as Balance drops and flash
     on hits (fur, skin, pads, and main cloth; not eyes, sash or Club).
   * everything else keeps its colour. Keep to ~8-12 materials.
6. **Face.** Don't model eyes, brows or mouths: FighterFace builds them on the
   anchors in the rig json (`face`: head centre `c`, radius `hr`, `spread`,
   `up`, `size`, `out` measured by ray onto your head, `look`, `aim`, `tilt`,
   `brow_up`, `brow_w`, `skin`, `brow`, `iris`, and two loader extras: `round`
   scales the eye whites' height (rounder below 1), `glint` scales the catchlights; `mouth`: point `p`, normal `n`,
   width `w`, `lip`, `tongue`, `rest`), so blinking, every expression and every
   victory face work unchanged. Model the head, muzzle, patches, nose, ears,
   cheeks; the renders show a stand-in face (`K.face_preview`).
7. **Pipeline helpers**: `K.blob` (union of primitives -> voxel remesh ->
   smooth -> decimate: one soft sculpted form), `K.shell` (cloth hugging a body
   part: bands, robes, vests, wraps, headbands, cut crisp by planes), `K.cut` +
   `K.paint` (crisp fur patterns), `K.surface` (place things on a surface by
   ray), `K.disc`, `K.ribbon`, `K.tube`, `K.lathe`, `K.bake_ao` (soft occlusion
   in vertex colour, the game multiplies it in).
   Pitfall: `K.chain` spaces its spheres by radius, so a long, thin chain
   becomes thousands of spheres. Use `K.tube` segments for thin ridges and
   keep `K.chain` for short tufts (or put it inside a `K.blob`). Cloth folds
   read best displaced into the shell itself (see `robe_folds` in panda.py).
8. **Budget**: about 12-16k triangles for the body, 1-3k for the Club (the code
   models are 25-45k). Detail goes where the top-down camera sees it: top of the
   head, shoulders, the front.
9. Build, `--import`, probe, then the review sheets (below). Run
   `tests/test_rules.gd` and `tests/smoke.sh`; commit on your branch.

## Review sheets

Headless first: the whole round can be made without opening a Godot window.

* `build_fighter.py ... --render <dir>` renders, per variant, front, 3/4, side,
  back, top, face and face 3/4 close-ups, the key poses (`poses()` in the fighter
  config, re-created from the game's own FighterAnim / ShowcasePose numbers), two
  match-camera views on an arena floor, and the Club (EEVEE, studio light, ink
  outline, stand-in face).
* `blender -b --python art/blender/make_review.py -- <animal> <review dir>
  --blender <render dir> --variants a,b [--engine <capture dir>] [--title "Name"]
  [--extra-face file.png:label]` writes `00_face`, `01_blender_<variant>`,
  `02_poses`, `03_match`, `04_before_after` and `index.png`. `--engine` adds the
  "before" (code model) captures; without it those cells are left out.
* `blender -b --python art/blender/review_sheet.py -- <spec.json>` lays any PNGs
  out in a labelled sheet if you need a custom one.
* In-engine captures (the real FighterFace face and expressions, the match next
  to other fighters) need **one short windowed run**; ask before opening a
  window: `godot --path . --window-size 320x180 -- --model-review <dir>
  --model-review-animal <animal> --model-review-variants ,blender,blender_gi`
  (`""` is the code model; files are `engine_<variant>_<shot>.png`).
* Deliver to `build/model_review/<date>-<animal>/` with `index.png` and
  `NOTES.md` (what changed, tri counts, follow-ups, recommendation, questions).

Note: `ModelKit.merge` caches baked meshes per key; the loader passes
`"<animal>:<variant>"` so a Blender variant never reuses code-model geometry.

## Leaping Tiger style guide

Feature-animation wuxia comedy: appealing, stylised 3D with the warmth of a
family kung-fu film, but every Fighter is **our own character**. Never copy an
existing film character's design, costume or markings.

* **Keep the persona.** Name, title, tagline, Club and personality stay as in
  `Rules.ANIMALS`; the overhaul makes them read better, not differently.
* **Shape language.** Heavies big, soft and round, low centre of mass; mediums
  athletic and balanced; lights small and wiry with big heads and ears. Sculpted,
  confident forms, no lumps or dents; silhouettes readable from the top-down
  match camera first.
* **Cute proportions.** A big head (about 40-45% of the height for heavies,
  more for lights), round full cheeks and muzzle, short limbs, mitt hands/paws
  with pads, smallish rounded ears.
* **Eyes.** Big, bright, wide open, lids up (no droopy half-lids at rest), both
  eyes looking at the same point (`aim`), a coloured iris, crisp catchlights.
  Strong readable brows. Markings round the eyes frame them (a panda's patches
  are soft upward teardrops), never read as bags or dark circles.
* **Mouth.** A real mouth that can grin; the resting face fits the persona
  (Master Bao: a jolly, confident grin with a little tongue).
* **Colour.** Warm, cinematic and saturated enough to look healthy: warm creamy
  whites (not grey or yellowed), rich darks with a hint of colour, warm blush.
  Limited palettes that sit on the ink-wash Arenas.
* **Shading.** Soft fur-like: the game's toon material with rim light, plus the
  baked soft occlusion; gentle fur tufts in the silhouette (cheeks, ears,
  elbows, tails) rather than hard edges.
* **Body detail, comical and crisp.** Detail is what reads at a glance, not
  noise: tufts in the silhouette (crown, cheeks, ear rims, elbows, ankles, a
  tail), scalloped fur edges where two fur colours meet, pads and little claws
  on paws and toes, a belly button. Keep every bit a clean, confident shape
  with a crisp outline; no thorny spikes, no plank-like creases.
* **Costume.** Kung-fu clothes with real detail: cloth wraps and bracers, sash
  knots with tails that sway, trims and piping, frog buttons, folds. The sash is
  always in the slot colour; other cloth never uses the four slot colours
  (red e8574b, blue 4f8fe6, yellow f2c14e, green 4fc287).
* **Clubs.** Exactly `reach` long along -Z, chunky and readable, with a grip
  and a few crafted details.
