"""Writes the before/after review-sheet spec for the octopus polish pass (round 3):

    python3 art/blender/bosses/octopus_polish_sheets.py <review_dir> > /tmp/polish_sheets.json
    blender -b --python art/blender/review_sheet.py -- /tmp/polish_sheets.json

<review_dir>/renders/{before,after}/octopus/pro/*.png   from octopus_review.py
<review_dir>/renders/{before,after}/props/<prop>/*.png  from octopus_props_review.py
<review_dir>/renders/{before,after}/props/match/*.png
<review_dir>/renders/engine/*.png                       from octopus_engine_shot.gd (Godot, with a window)
    -> <review_dir>/*.png and index.png. "before" is rendered from a copy of the round-2 files
(OCTOPUS_ASSETS=<the copy>), "after" from assets/. Sheets whose renders are missing are skipped,
and POLISH_SHEETS=a,b limits which are written (for a partial look while working).
"""
import json
import os
import sys

out = os.path.abspath(sys.argv[1])
R = os.path.join(out, "renders")
NAMES = {"crab": "Caddy crab", "barrel": "Barrel", "tee": "Golf tee", "crate": "Cargo crate",
         "sailor": "Sailor", "gull": "Gull", "lantern": "Ship lantern"}
CLIPS = {"crab": ["Scuttle", "Carry", "Launched", "Deliver"], "sailor": ["Cower", "Flee", "Cheer"],
         "gull": ["Fly", "Scatter"]}
OCTO_CLIPS = ["Idle", "PracticeSwing", "Swing", "Clash", "Heave", "Ink", "Regrip", "Stunned", "Rage", "Defeated",
              "Sink", "Slither", "Rise"]
TURN = [("turn_front.png", "front"), ("turn_q34.png", "3/4"), ("turn_side.png", "side"),
        ("turn_back.png", "back"), ("turn_top.png", "top")]
WHEN = ("before", "after")


def img(*p):
    return os.path.join(R, *p)


def cell(when, path, text):
    return {"img": img(when, *path), "label": f"{when.upper()}  {text}"}


sheets = []
sheets.append({"out": f"{out}/octopus_turntable.png",
               "title": "Master Eight-Iron (variant A, the visor): turntable, before and after the polish",
               "note": "at the stern rail, tentacles 1 and 2 shown. Same size, nodes, bones, clips and materials; "
                       "one lofted mantle (no bands on the back), a clearer face, curling arms",
               "cols": 5, "cell": [400, 400],
               "cells": [cell(w, ("octopus", "pro", p), f"octopus: {t}") for w in WHEN for p, t in TURN]})
FACES = [("face_front.png", "rest"), ("face_q34.png", "rest 3/4"), ("face_tsk.png", "tsk"), ("face_clash.png", "Clash"),
         ("face_heave.png", "Heave"), ("face_rage.png", "Rage"), ("face_stunned.png", "Stunned")]
sheets.append({"out": f"{out}/octopus_face.png", "title": "Master Eight-Iron: face and expressions, before and after",
               "note": "rest (smug: half lids, one brow up, monocle), the PracticeSwing 'tsk', Clash (monocle pops), "
                       "Heave, Rage, Stunned",
               "cols": 7, "cell": [300, 300],
               "cells": [cell(w, ("octopus", "pro", p), f"octopus: {t}") for w in WHEN for p, t in FACES]})
MATCH = [("match_idle.png", "Idle"), ("match_swing.png", "Swing (impact)"), ("match_heave.png", "Heave"),
         ("match_stunned.png", "Stunned"), ("match_near.png", "the closer 1.25x camera"),
         ("match_zoom.png", "zoom (fov 22) on the stern")]
sheets.append({"out": f"{out}/octopus_match_camera.png",
               "title": "Master Eight-Iron at the boss camera (1.5 x (0,17,13), fov 50), real distance: before | after",
               "note": "Tiger, Panda and Rabbit on the deck for scale; the octopus on the far (stern) rail",
               "cols": 2, "cell": [760, 428],
               "cells": [cell(w, ("octopus", "pro", p), f"octopus: {t}") for p, t in MATCH for w in WHEN]})
for tag, props in (("a", ["crab", "barrel", "tee", "crate"]), ("b", ["sailor", "gull", "lantern"])):
    sheets.append({"out": f"{out}/props_turntables_{tag}.png",
                   "title": "Props, before and after: " + ", ".join(NAMES[p] for p in props),
                   "note": "two rows per prop (before, after): front, 3/4, side, back, top, on a patch of deck at the "
                           "same camera distance (so the crab's 1.3x shows). After: one draw call per mesh "
                           "(colours and soft shading in the vertex colour)",
                   "cols": 5, "cell": [340, 340],
                   "cells": [cell(w, ("props", prop, p), f"{NAMES[prop]}: {t}")
                             for prop in props for w in WHEN for p, t in TURN]})
sheets.append({"out": f"{out}/props_faces.png", "title": "Faces: the caddy crab and the sailor, before and after",
               "cols": 4, "cell": [420, 420],
               "cells": [cell(w, ("props", prop, "face.png"), NAMES[prop]) for prop in ("crab", "sailor") for w in WHEN]})
PM = [("match_after.png", "the boss camera"), ("match_near.png", "the closer 1.25x camera"),
      ("zoom_stern.png", "zoom (fov 20): the stern, tee and crabs"), ("zoom_mast.png", "zoom: mast, crate, sailors, lanterns"),
      ("zoom_bow.png", "zoom: bow side, fleeing and cheering")]
sheets.append({"out": f"{out}/props_match_camera.png",
               "title": "The whole fight at the boss camera (1.5 x (0,17,13), fov 50), real distance: before | after",
               "note": "crabs carrying clubs along the rail and one launched, a barrel teed up at the stern and one rolling, "
                       "crates (one loose), sailors cowering, fleeing and cheering, gulls, two lanterns on the mast",
               "cols": 2, "cell": [760, 428],
               "cells": [cell(w, ("props", "match", p), t) for p, t in PM for w in WHEN]})
ENGINE = [("engine_boss_camera.png", "the boss camera"), ("engine_zoom_octopus.png", "zoom: the octopus"),
          ("engine_zoom_stern.png", "zoom: the stern, tee, crabs"), ("engine_zoom_mast.png", "zoom: mast, crates, sailors")]
sheets.append({"out": f"{out}/engine.png",
               "title": "In Godot (after): the files as the engine imports and shades them, at the boss camera",
               "note": "from octopus_engine_shot.gd, a stand-in sun and sky (not the arena's own light). The props' colours and "
                       "the octopus's soft shading come from the vertex colour, switched on by the import scripts",
               "cols": 2, "cell": [760, 428],
               "cells": [{"img": img("engine", p), "label": f"AFTER, in Godot  {t}"} for p, t in ENGINE]})
for prop, clips in CLIPS.items():
    cells = []
    for c in clips:
        cells += [{"img": img("after", "props", prop, f"clip_{c}_{i}.png"), "label": f"AFTER  {NAMES[prop]}: {c} {i * 25}%"}
                  for i in range(5)]
    sheets.append({"out": f"{out}/clips_{prop}.png", "title": f"{NAMES[prop]} (after): every clip still plays, five frames each",
                   "note": "the clips are the round-2 ones, unchanged apart from the crab's size", "cols": 5,
                   "cell": [300, 300], "cells": cells})
for tag, clips in (("a", OCTO_CLIPS[:5]), ("b", OCTO_CLIPS[5:10]), ("c", OCTO_CLIPS[10:])):
    cells = []
    for c in clips:
        cells += [{"img": img("after", "octopus", "pro", f"clip_{c}_{i}.png"), "label": f"AFTER  {c} {i * 25}%: tentacle"}
                  for i in range(5)]
        cells += [{"img": img("after", "octopus", "pro", f"clipbody_{c}_{i}.png"), "label": f"AFTER  {c} {i * 25}%: body"}
                  for i in range(5)]
    sheets.append({"out": f"{out}/octopus_clips_{tag}.png",
                   "title": f"Master Eight-Iron (after): clips still play on the new mesh ({', '.join(clips)})",
                   "note": "per clip: tentacle_1 from the deck, then the body (the travel clips: from outboard). "
                           "Clip lengths and the Swing, PracticeSwing and Clash timing are unchanged",
                   "cols": 5, "cell": [300, 300], "cells": cells})
sheets = [s for s in sheets if all(os.path.exists(c["img"]) for c in s["cells"])]
ONLY = os.environ.get("POLISH_SHEETS")
if ONLY:
    sheets = [s for s in sheets if os.path.basename(s["out"])[:-4] in ONLY.split(",")]
else:
    sheets.append({"out": f"{out}/index.png",
                   "title": "Giant Octopus fight: polish pass (round 3), model review (2026-12-11)",
                   "cols": 4, "cell": [560, 400],
                   "cells": [{"img": s["out"], "label": os.path.basename(s["out"])} for s in sheets]})
json.dump(sheets, sys.stdout, indent=1)
