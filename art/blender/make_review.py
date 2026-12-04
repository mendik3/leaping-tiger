"""The standard review sheets for one Fighter, headless:

    blender -b --python art/blender/make_review.py -- <animal> <review_dir> \
        --engine <dir of ModelReview PNGs> --blender <dir of build_fighter --render PNGs> \
        --variants classic,gi [--title "Master Bao"] [--extra-face <png>:<label>,...]

Engine tags: "code" (the code model) and, per Blender variant, "blender" (the
first) and "blender_<variant>". Writes into <review_dir>:
  00_face.png         face before/after: code model, Blender renders, in engine
  01_blender_<v>.png  Blender renders per variant (turntable, face, Club)
  02_turntable.png    in engine, every model from five sides
  03_expressions.png  in engine, the face's expressions
  04_poses.png        in engine, key poses
  05_match.png        the match camera, next to two other fighters
  06_before_after.png the code model next to each variant
  index.png           all of the above
"""

import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import review_sheet as RS  # noqa: E402

TURN = ["front", "34", "side", "back", "top"]
FACES = ["neutral", "joy", "smug", "focused", "pained", "dizzy", "blink"]
POSES = [("idle_select", "select-screen pose"), ("select_flourish", "select flourish"), ("charge", "charge"),
         ("swing", "swing"), ("parry", "parry"), ("victory_a", "victory 0.6 s"), ("victory_b", "victory 1.6 s"),
         ("victory_c", "victory 3.0 s")]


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
    eng, bl = a["engine"], a["blender"]
    variants = a.get("variants", "classic").split(",")
    title = a.get("title", animal)
    tags = [("code", "code model (today)")] + [("blender" if i == 0 else f"blender_{v}", f"Blender: {v}")
                                                for i, v in enumerate(variants)]
    E = lambda tag, shot: os.path.join(eng, f"engine_{tag}_{shot}.png")
    B = lambda v, shot: os.path.join(bl, f"blender_{animal}_{v}_{shot}.png")
    sheets = []
    # Face, before and after.
    cells = [{"img": E("code", "face_neutral"), "label": "before: code model, resting"},
             {"img": E("code", "face_joy"), "label": "before: code model, joy"}]
    for extra in filter(None, a.get("extra-face", "").split(",")):
        img, label = extra.split(":", 1)
        cells.append({"img": img, "label": label})
    for i, v in enumerate(variants):
        tag = tags[i + 1][0]
        cells += [{"img": B(v, "face"), "label": f"after ({v}): Blender render"},
                  {"img": E(tag, "face_neutral"), "label": f"after ({v}): in engine, resting"},
                  {"img": E(tag, "face_joy"), "label": f"after ({v}): in engine, joy"}]
    sheets.append({"out": f"{d}/00_face.png", "title": f"{title}: the face, before and after", "cols": 4,
                   "cell": [420, 420], "cells": cells,
                   "note": "In-engine faces are the game's own eyes, brows and mouths (FighterFace) on the new head."})
    for v in variants:
        sheets.append({"out": f"{d}/01_blender_{v}.png", "title": f"{title}, {v}: Blender renders (EEVEE, studio light)",
                       "cols": 4, "cell": [400, 440],
                       "cells": [{"img": B(v, s), "label": s} for s in TURN + ["face"]] +
                                [{"img": os.path.join(bl, f"blender_{animal}_club.png"), "label": "Club (placeholder)"}],
                       "note": "Eyes, brows and mouth in these renders are a stand-in for the game's (built in engine)."})
    cells = []
    for tag, label in tags:
        cells += [{"big": label}] + [{"img": E(tag, s), "label": s} for s in TURN]
    sheets.append({"out": f"{d}/02_turntable.png", "title": f"{title}: turntable in engine (dojo light)", "cols": 6,
                   "cell": [300, 340], "cells": cells})
    cells = []
    for tag, label in tags:
        cells += [{"big": label}] + [{"img": E(tag, "face_" + s), "label": s} for s in FACES]
    sheets.append({"out": f"{d}/03_expressions.png", "title": f"{title}: expressions in engine", "cols": 8,
                   "cell": [260, 260], "cells": cells})
    cells = []
    for tag, label in tags:
        cells += [{"big": label}] + [{"img": E(tag, "pose_" + s), "label": l} for s, l in POSES]
    sheets.append({"out": f"{d}/04_poses.png", "title": f"{title}: key poses in engine (the game's own animation)",
                   "cols": 8, "cell": [300, 300], "cells": cells})
    cells = [{"img": E(tag, "match"), "label": f"{label}: match camera"} for tag, label in tags]
    cells += [{"img": E(tag, "match_close"), "label": f"{label}: closer, from above"} for tag, label in tags]
    sheets.append({"out": f"{d}/05_match.png", "title": f"{title}: from the match camera, with {a.get('others', 'two others')}",
                   "cols": len(tags), "cell": [640, 380], "cells": cells})
    cells = []
    for tag, label in tags:
        cells += [{"big": label}] + [{"img": E(tag, s), "label": l} for s, l in
                                     (("34", "3/4"), ("top", "from above"), ("pose_idle_select", "select pose"),
                                      ("match_close", "in a match"))]
    sheets.append({"out": f"{d}/06_before_after.png", "title": f"{title}: before and after", "cols": 5,
                   "cell": [360, 360], "cells": cells})
    for s in sheets:
        RS.sheet(s)
    RS.sheet({"out": f"{d}/index.png", "title": f"{title}: model review", "cols": 4, "cell": [520, 340],
              "note": "Sheets in this folder; NOTES.md has the details and the questions.",
              "cells": [{"img": s["out"], "label": os.path.basename(s["out"])} for s in sheets]})


main()
