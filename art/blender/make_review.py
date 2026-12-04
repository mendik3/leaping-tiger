"""The standard review sheets for one Fighter, headless (Blender renders; no game window):

    blender -b --python art/blender/make_review.py -- <animal> <review_dir> \
        --blender <dir of build_fighter --render PNGs> --variants classic,gi \
        [--engine <dir of ModelReview PNGs of the code model, the "before">] \
        [--title "Master Bao"] [--extra-face <png>:<label>,...] \
        [--prev <render dir of the last round> --prev-label "round 1"] \
        [--ingame <dir of ModelReview PNGs of the new variants (engine_blender[_v]_*.png)>]

With --prev, "before" is the last round (its Blender renders) instead of the code model;
with --ingame, 05_in_game.png shows the game's own face, expressions and match view.

Writes into <review_dir>: 00_face.png (before/after), 01_blender_<v>.png (turntable,
face, Club), 02_poses.png, 03_match.png, 04_before_after.png and index.png.
"""

import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import review_sheet as RS  # noqa: E402

TURN = ["front", "34", "side", "back", "top"]
POSES = [("select", "idle_select", "select-screen pose"), ("swing", "swing", "swing"),
         ("belly_bounce", "belly_bounce", "combo finisher: Belly Bounce"),
         ("avalanche", "avalanche_roll", "Signature: Dumpling Avalanche"),
         ("victory_roll", "victory_roll", "victory: belly-roll"), ("victory_snack", "victory_bun", "victory: snack")]


def args():
    a = sys.argv[sys.argv.index("--") + 1:]
    out = {"animal": a[0], "dir": a[1]}
    i = 2
    while i < len(a):
        out[a[i][2:]] = a[i + 1]
        i += 2
    return out


def main():
    a = args()
    animal, d = a["animal"], a["dir"]
    bl, eng = a["blender"], a.get("engine")
    variants = a.get("variants", "classic").split(",")
    title = a.get("title", animal)
    prev, plabel, ing = a.get("prev"), a.get("prev-label", "last round"), a.get("ingame")
    P = lambda v, shot: os.path.join(prev, f"blender_{animal}_{v}_{shot}.png")
    G = lambda v, shot: os.path.join(ing, f"engine_blender{'' if v == variants[0] else '_' + v}_{shot}.png")
    E = lambda shot: os.path.join(eng, f"engine_code_{shot}.png") if eng else ""
    B = lambda v, shot: os.path.join(bl, f"blender_{animal}_{v}_{shot}.png")
    sheets = []
    cells = []
    if prev:
        for v in variants:
            cells += [{"img": P(v, "face"), "label": f"before ({plabel}): {v}"},
                      {"img": P(v, "face34"), "label": f"before ({plabel}): {v}, 3/4"}]
    elif eng:
        cells += [{"img": E("face_neutral"), "label": "before: code model (in game)"},
                  {"img": E("face_joy"), "label": "before: code model, joy"}]
    for extra in filter(None, a.get("extra-face", "").split(",")):
        img, label = extra.split(":", 1)
        cells.append({"img": img, "label": label})
    for v in variants:
        cells += [{"img": B(v, "face"), "label": f"after: {v}"}, {"img": B(v, "face34"), "label": f"after: {v}, 3/4"}]
    sheets.append({"out": f"{d}/00_face.png", "title": f"{title}: the face, before and after", "cols": 4,
                   "cell": [440, 400], "cells": cells,
                   "note": "After: Blender renders; their eyes, brows and grin are a stand-in for the game's own "
                           "(FighterFace builds them in engine on the same anchors)."})
    for v in variants:
        sheets.append({"out": f"{d}/01_blender_{v}.png", "title": f"{title}, {v}: turntable (Blender EEVEE, studio light)",
                       "cols": 4, "cell": [400, 440],
                       "cells": [{"img": B(v, s), "label": s} for s in TURN] +
                                [{"img": B(v, "face"), "label": "face"}, {"img": B(v, "face34"), "label": "face 3/4"},
                                 {"img": os.path.join(bl, f"blender_{animal}_club.png"), "label": "bamboo Club"}]})
    cells = []
    for v in variants:
        cells += [{"big": f"after: {v}"}] + [{"img": B(v, "pose_" + b), "label": l} for b, _e, l in POSES]
    sheets.append({"out": f"{d}/02_poses.png", "title": f"{title}: key poses (the game's own animation numbers)",
                   "cols": 7, "cell": [300, 300], "cells": cells})
    cells = []
    if eng:
        cells += [{"img": E("match"), "label": "before: match camera, with Captain Salmon and Tig-Hu"},
                  {"img": E("match_close"), "label": "before: closer"}]
    for v in variants:
        cells += [{"img": B(v, "match"), "label": f"after ({v}): match camera, real size"},
                  {"img": B(v, "match_close"), "label": f"after ({v}): closer"}]
    sheets.append({"out": f"{d}/03_match.png", "title": f"{title}: from the match camera", "cols": 2,
                   "cell": [720, 405], "cells": cells})
    cells = []
    rows = ([("before: code model", lambda s: E(s))] if eng and not prev else []) + \
        [(f"{plabel}: {v}", lambda s, v=v: P(v, s)) for v in (variants if prev else [])] + \
        [(f"after: {v}", lambda s, v=v: B(v, s)) for v in variants]
    for label, f in rows:
        cells += [{"big": label}] + [{"img": f(s), "label": s} for s in ("front", "34", "back", "top")]
    sheets.append({"out": f"{d}/04_before_after.png", "title": f"{title}: before and after", "cols": 5,
                   "cell": [340, 380], "cells": cells})
    if ing:
        faces = ["neutral", "joy", "smug", "focused", "pained", "dizzy", "blink"]
        cells = []
        for v in variants:
            cells += [{"big": f"in game: {v}"}] + [{"img": G(v, "face_" + e), "label": e} for e in faces]
        sheets.append({"out": f"{d}/05_in_game_faces.png", "title": f"{title}: in game, FighterFace expressions",
                       "cols": 8, "cell": [260, 280], "cells": cells,
                       "note": "Captured in Godot (one short windowed --model-review run): the real eyes, brows and mouths."})
        cells = []
        for v in variants:
            cells += [{"img": G(v, "front"), "label": f"{v}: front"}, {"img": G(v, "34"), "label": f"{v}: 3/4"},
                      {"img": G(v, "pose_idle_select"), "label": f"{v}: select pose"},
                      {"img": G(v, "pose_belly_bounce"), "label": f"{v}: Belly Bounce"}]
        sheets.append({"out": f"{d}/06_in_game_body.png", "title": f"{title}: in game, toon material and animation",
                       "cols": 4, "cell": [360, 400], "cells": cells})
        cells = []
        for v in variants:
            cells += [{"img": G(v, "match"), "label": f"{v}: match camera, next to Captain Salmon and Tig-Hu"},
                      {"img": G(v, "match_close"), "label": f"{v}: closer"}]
        sheets.append({"out": f"{d}/07_in_game_match.png", "title": f"{title}: in game, the match camera", "cols": 2,
                       "cell": [720, 405], "cells": cells})
    for s in sheets:
        RS.sheet(s)
    RS.sheet({"out": f"{d}/index.png", "title": f"{title}: model review", "cols": 3, "cell": [600, 380],
              "note": "Sheets in this folder; NOTES.md has the details and the questions.",
              "cells": [{"img": s["out"], "label": os.path.basename(s["out"])} for s in sheets]})


main()
