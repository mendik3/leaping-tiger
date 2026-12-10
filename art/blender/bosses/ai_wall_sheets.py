"""Writes the review-sheet spec for the renders made by ai_wall_review.py:

    python3 art/blender/bosses/ai_wall_sheets.py <review_dir> > /tmp/ai_wall_sheets.json
    blender -b --python art/blender/review_sheet.py -- /tmp/ai_wall_sheets.json

<review_dir>/renders/*.png -> <review_dir>/*.png and index.png.
"""
import json
import os
import sys

out = os.path.abspath(sys.argv[1])
R = os.path.join(out, "renders")
DATE = os.path.basename(out)[:10]


def c(png, label):
    return {"img": os.path.join(R, png), "label": f"AI wall: {label}"}


sheets = [
    {"out": f"{out}/views.png", "title": "LAO-9000 AI wall: views (Tiger at its foot for scale)",
     "note": "faces: a stand-in drawing (the game draws the face); central 3x3 = one giant face, the rest scrolling text",
     "cols": 3, "cell": [640, 360],
     "cells": [c("front.png", "front"), c("q34.png", "3/4"), c("side.png", "side"),
               c("back.png", "back 3/4"), c("top.png", "top"), c("before_q34.png", "BEFORE: the shrine monitor, same camera")]},
    {"out": f"{out}/match_camera.png",
     "title": "AI wall: the match camera at real distance (fov 50), wall origin at (0, 0, -19.5), arena radius 18",
     "note": "Fighters: tiger, panda, monkey by the wall, rabbit and bear mid-arena. Centred on the arena the top row is cut off; "
             "centred 6 m toward the wall it shows whole",
     "cols": 2, "cell": [800, 450],
     "cells": [c("match_near.png", "zoom 1.7, centred (AI_CAMERA_NEAR)"), c("match_far.png", "zoom 2.05, centred (AI_CAMERA_FAR)"),
               c("match_drift.png", "zoom 1.7, centre 6 m toward the wall (suggested)"),
               c("match_near_broken.png", "zoom 1.7, every part Broken"),
               c("match_usual.png", "the usual camera (zoom 1.0), for reference"),
               c("before_match_near.png", "BEFORE: shrine monitor at AI_START, zoom 1.7")]},
    {"out": f"{out}/parts.png", "title": "AI wall: breakable parts, Intact vs Broken",
     "note": "fans: Intact > Blades spins about its local Z; Broken has bent static blades. Side screens: cracked glass, knocked askew. "
             "Antenna: snapped, dish fallen",
     "cols": 4, "cell": [480, 270],
     "cells": [c("part_fan_l_intact.png", "Part_fan_l Intact"), c("part_fan_l_broken.png", "Part_fan_l Broken"),
               c("part_fan_r_intact.png", "Part_fan_r Intact"), c("part_fan_r_broken.png", "Part_fan_r Broken"),
               c("part_screen_l_intact.png", "Part_screen_l Intact"), c("part_screen_l_broken.png", "Part_screen_l Broken"),
               c("part_screen_r_intact.png", "Part_screen_r Intact"), c("part_screen_r_broken.png", "Part_screen_r Broken"),
               c("part_antenna_intact.png", "Part_antenna Intact"), c("part_antenna_broken.png", "Part_antenna Broken"),
               c("q34_intact.png", "all Intact"), c("q34_broken.png", "all Broken")]},
    {"out": f"{out}/names.png", "title": "AI wall: node names (front view)",
     "note": "Screen_NN / Muzzle_NN left to right as seen from the arena, top row first; Socket_0..3 on the plinth; "
             "Part_* with Intact and Broken children",
     "cols": 1, "cell": [1600, 900], "cells": [c("names.png", "names")]},
]
sheets.append({"out": f"{out}/index.png", "title": f"LAO-9000 AI wall: review ({DATE})", "cols": 2, "cell": [900, 560],
               "cells": [{"img": s["out"], "label": os.path.basename(s["out"])} for s in sheets]})
json.dump(sheets, sys.stdout, indent=1)
