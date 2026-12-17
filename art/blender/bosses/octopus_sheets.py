"""Writes the review-sheet spec for the renders made by octopus_review.py:

    python3 art/blender/bosses/octopus_sheets.py <review_dir> > /tmp/octopus_sheets.json
    blender -b --python art/blender/review_sheet.py -- /tmp/octopus_sheets.json

<review_dir>/renders/{pro,laird}/*.png -> <review_dir>/*.png and index.png.
"""
import json
import os
import sys

out = os.path.abspath(sys.argv[1])
R = os.path.join(out, "renders")
DATE = os.path.basename(out)[:10] if os.path.basename(out)[:2] == "20" else os.path.basename(os.path.dirname(out))[:10] + ", " + os.path.basename(out)
NAMES = {"pro": "A club pro (visor)", "laird": "B old laird (tweed cap)"}
LABELS = [lab for lab in ("pro", "laird") if os.path.isdir(os.path.join(R, lab))]
CLIPS = ["Idle", "PracticeSwing", "Swing", "Clash", "Heave", "Ink", "Regrip", "Stunned", "Rage", "Defeated"]


def cell(label, png, text):
    return {"img": os.path.join(R, label, png), "label": f"{NAMES[label]}: {text}"}


sheets = []
turn = [("turn_front.png", "front"), ("turn_q34.png", "3/4"), ("turn_side.png", "side"),
        ("turn_back.png", "back"), ("turn_top.png", "top")]
sheets.append({"out": f"{out}/turntable.png",
               "title": "Master Eight-Iron: turntable at the stern rail (tentacles 1 and 2 shown, 0 and 3 hidden)",
               "note": "rows: " + ", ".join(NAMES[lab] for lab in LABELS),
               "cols": 5, "cell": [380, 380],
               "cells": [cell(lab, p, t) for lab in LABELS for p, t in turn]})
sheets.append({"out": f"{out}/match_camera.png",
               "title": "Master Eight-Iron on the Drifting Junk: the boss camera (1.5 x (0,17,13), fov 50) at real distance",
               "note": "Tiger, Panda and Rabbit on the deck for scale; the octopus on the far (stern) rail facing the camera. "
                       "Idle, Swing (impact), Heave, Stunned; the closer 1.25 x camera; a zoom (fov 22) on the stern",
               "cols": 3, "cell": [560, 315],
               "cells": [cell(lab, p, t) for lab in LABELS for p, t in
                         [("match_idle.png", "Idle"), ("match_swing.png", "Swing (impact)"), ("match_heave.png", "Heave"),
                          ("match_stunned.png", "Stunned"), ("match_near.png", "near camera (1.25x)"),
                          ("match_zoom.png", "zoom on the stern")]]})
sheets.append({"out": f"{out}/face.png", "title": "Master Eight-Iron: face close-ups",
               "note": "rest (smug: half lids, one brow up, monocle), the PracticeSwing 'tsk', Clash (monocle pops), "
                       "Heave (strain), Rage, Stunned (head on the deck, eyes spinning)",
               "cols": 7, "cell": [300, 300],
               "cells": [cell(lab, p, t) for lab in LABELS for p, t in
                         [("face_front.png", "rest"), ("face_q34.png", "rest 3/4"), ("face_tsk.png", "tsk"),
                          ("face_clash.png", "Clash"), ("face_heave.png", "Heave"), ("face_rage.png", "Rage"),
                          ("face_stunned.png", "Stunned")]]})
for lab in LABELS[:1]:
    for group, clips in (("a", CLIPS[:5]), ("b", CLIPS[5:])):
        cells = []
        for c in clips:
            cells += [cell(lab, f"clip_{c}_{i}.png", f"{c} {i*25}%: tentacle") for i in range(5)]
            cells += [cell(lab, f"clipbody_{c}_{i}.png", f"{c} {i*25}%: body") for i in range(5)]
        sheets.append({"out": f"{out}/clips_{group}.png",
                       "title": f"Master Eight-Iron: clip strips ({', '.join(clips)}), five frames each",
                       "note": "per clip: the top row is tentacle_1 seen from the deck, the bottom row the body. "
                               "Every clip moves all four tentacles alike; the game plays one tentacle's tracks for a single swing",
                       "cols": 5, "cell": [300, 300], "cells": cells})
sheets.append({"out": f"{out}/arena.png", "title": "The Drifting Junk (junk_deck): deck and rail, mast and sail, club Prop",
               "note": "top: the whole deck from above (bow at the bottom); 3/4 from the bow; the 1.25x camera. "
                       "The rim is two rings of 12 sectors that can crumble away",
               "cols": 2, "cell": [700, 520],
               "cells": [cell(LABELS[0], "arena_top.png", "from above"), cell(LABELS[0], "arena_q34.png", "3/4"),
                         cell(LABELS[0], "arena_bow.png", "from behind the stern"), cell(LABELS[0], "match_near.png", "near camera")]})
ONLY = os.environ.get("OCTOPUS_SHEETS")    # e.g. "turntable,match_camera,face" for a partial round
if ONLY:
    sheets = [s for s in sheets if os.path.basename(s["out"])[:-4] in ONLY.split(",")]
sheets.append({"out": f"{out}/index.png", "title": f"Master Eight-Iron, the Giant Octopus: model review ({DATE})",
               "cols": 3, "cell": [700, 460],
               "cells": [{"img": s["out"], "label": os.path.basename(s["out"])} for s in sheets]})
json.dump(sheets, sys.stdout, indent=1)
