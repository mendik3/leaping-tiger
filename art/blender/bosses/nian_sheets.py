"""Writes the review-sheet spec for the Marionette Nian and its stage:

    blender -b --python art/blender/bosses/nian.py -- --render <review>/renders/nian
    blender -b --python art/blender/bosses/puppet_stage.py -- --render <review>/renders/stage
    python3 art/blender/bosses/nian_sheets.py <review> [<concept.jpg> <round-1 turntable.png>] > /tmp/nian_sheets.json
    blender -b --python art/blender/review_sheet.py -- /tmp/nian_sheets.json

-> <review>/*.png and <review>/index.png.
"""
import json
import os
import sys

out = os.path.abspath(sys.argv[1])
N = os.path.join(out, "renders", "nian")
S = os.path.join(out, "renders", "stage")
CONCEPT = sys.argv[2] if len(sys.argv) > 2 else ""
ROUND1 = sys.argv[3] if len(sys.argv) > 3 else ""


def n(png, label):
    return {"img": os.path.join(N, png), "label": f"Nian: {label}"}


def s(png, label):
    return {"img": os.path.join(S, png), "label": label}


CABLES = "green cables are review stand-ins drawn straight up from the string_* nodes; the client draws the real ones"
sheets = [
    {"out": f"{out}/turntable.png", "title": "Marionette Nian: turntable against the night sky (Idle, 0 s)",
     "note": CABLES, "cols": 5, "cell": [380, 380],
     "cells": [n(f"turn_{k}.png", t) for k, t in (("front", "front"), ("q34", "3/4"), ("side", "side"),
                                                 ("back", "back"), ("top", "top"))]},
    {"out": f"{out}/match_camera.png",
     "title": "Marionette Nian: the match camera on the Shadow Puppet Stage, beside Tiger and Panda",
     "note": "Client.CAMERA_POS (0,17,13) x the Boss camera's zoom 1.4 (usual) and 1.85 (far), fov 50; model at 1:1. "
             + CABLES, "cols": 3, "cell": [560, 315],
     "cells": [n("match_toward_140.png", "facing the camera, zoom 1.4"), n("match_toward_185.png", "zoom 1.85"),
               n("match_toward_zoom.png", "same camera, fov 24 (crop)"),
               n("match_left_140.png", "facing screen-left"), n("match_swipe_140.png", "Swipe_L strike"),
               n("match_swipe_185.png", "Swipe_L, zoom 1.85"),
               n("match_stomp_140.png", "Stomp_R rearing"), n("match_dance_140.png", "Dance"),
               n("match_collapse_140.png", "Collapse end, strings gone"),
               n("match_big_toward_140.png", "IF the sim were raised 1.4x: zoom 1.4"),
               n("match_big_swipe_140.png", "IF raised 1.4x: Swipe_L")]},
    {"out": f"{out}/face.png", "title": "Marionette Nian: face close-ups (the jaw hangs open at rest: the painted grin)",
     "cols": 3, "cell": [460, 460],
     "cells": [n("face_front.png", "front"), n("face_q34.png", "3/4"), n("face_top.png", "from above")]},
    {"out": f"{out}/poses.png", "title": "Marionette Nian: key frames of every clip (time in s)",
     "note": "stiff snapped poses; children trail their parent's snap. " + CABLES, "cols": 6, "cell": [300, 300],
     "cells": [n(f"pose_{c}_{int(t * 100):03d}.png", f"{c} {t:.2f}") for c, t in
               (("Idle", .7), ("Idle", 1.6), ("Swipe_L", .55), ("Swipe_L", .74), ("Swipe_R", .74),
                ("Stomp_L", .6), ("Stomp_L", .9), ("HornCharge", .5), ("HornCharge", 1.0), ("HornRun", .2),
                ("Dance", .3), ("Dance", 1.05), ("Flinch", .2), ("Cower", .5), ("Rage", .45), ("Rage", 1.2),
                ("Collapse", .4), ("Collapse", 2.4))]},
    {"out": f"{out}/cut_strings.png",
     "title": "Marionette Nian: cut strings. LimbCut_<limb> (the flop) and LimbLimp_<limb> (the dangle) over Idle",
     "note": "the cut limb's cable is left out. Last: Swipe_R with the fl, hl and head strings cut", "cols": 4,
     "cell": [340, 340],
     "cells": [n("pose_LimbCut_fl_012.png", "LimbCut_fl 0.12"), n("pose_LimbLimp_fl_050.png", "LimbLimp_fl"),
               n("pose_LimbCut_hr_012.png", "LimbCut_hr 0.12"), n("pose_LimbLimp_hr_050.png", "LimbLimp_hr"),
               n("pose_LimbCut_head_012.png", "LimbCut_head 0.12"), n("pose_LimbLimp_head_050.png", "LimbLimp_head"),
               n("pose_ThreeCut_Swipe_R.png", "three cut, still swiping")]},
    {"out": f"{out}/before_after.png", "title": "Marionette Nian: the picked concept, round 1 and round 2",
     "cols": 3, "cell": [600, 340],
     "cells": [{"img": CONCEPT, "label": "concept option 2, the shadow puppet (the pick)"},
               {"img": ROUND1, "label": "before: round 1 turntable (red and gold lacquer, tassel mane)"},
               n("turn_q34.png", "after: round 2, 3/4")]},
]
sheets.append({"out": f"{out}/index.png", "title": "Marionette Nian: review round 2 (2026-12-17)",
               "note": "restyled toward concept option 2; the stage pieces are unchanged this round", "cols": 3, "cell": [640, 420],
               "cells": [{"img": sh["out"], "label": os.path.basename(sh["out"])} for sh in sheets]})
json.dump(sheets, sys.stdout, indent=1)
