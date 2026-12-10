"""Writes the review-sheet spec for the boar renders made by boar_review.py:

    python3 art/blender/bosses/boar_sheets.py <review_dir> > /tmp/boar_sheets.json
    blender -b --python art/blender/review_sheet.py -- /tmp/boar_sheets.json

<review_dir>/renders/{before,brute,guardian}/*.png -> <review_dir>/*.png and index.png.
"""
import json
import os
import sys

out = os.path.abspath(sys.argv[1])
R = os.path.join(out, "renders")
NAMES = {"before": "before", "brute": "A brute", "guardian": "B guardian"}
LABELS = ["before", "brute", "guardian"]


def cell(label, png, text):
    return {"img": os.path.join(R, label, png), "label": f"{NAMES[label]}: {text}"}



sheets = []
turn = [("turn_front.png", "front"), ("turn_q34.png", "3/4"), ("turn_side.png", "side"),
        ("turn_back.png", "back"), ("turn_top.png", "top")]
sheets.append({"out": f"{out}/turntable.png", "title": "Grove boar: turntable. Rows: before (Codex), A heavy brute (recommended), B sacred guardian",
               "cols": 5, "cell": [360, 360],
               "cells": [cell(lab, p, t) for lab in LABELS for p, t in turn]})
sheets.append({"out": f"{out}/match_camera.png",
               "title": "Grove boar: the match camera (0,17,13, fov 50) at real distance, beside Tiger and Panda",
               "note": "rows: before (Codex), A heavy brute (recommended), B sacred guardian. First column: the full "
                       "frame; then the same camera zoomed (fov 20), the boar facing screen-left, the camera, and away.",
               "cols": 4, "cell": [480, 270],
               "cells": [cell(lab, p, t) for lab in LABELS for p, t in
                         [("match_left.png", "full frame, facing left"), ("match_left_zoom.png", "facing left"),
                          ("match_toward_zoom.png", "facing the camera"), ("match_away_zoom.png", "facing away")]]})
sheets.append({"out": f"{out}/match_clips.png",
               "title": "Grove boar: key frames from the match camera (zoomed), boar heading screen-right and away",
               "note": "rows: before (Codex), A heavy brute (recommended), B sacred guardian",
               "cols": 4, "cell": [480, 270],
               "cells": [cell(lab, f"match_{c}_zoom.png", c) for lab in LABELS
                         for c in ("Windup", "Charge", "Crash", "Stunned")]})
sheets.append({"out": f"{out}/face.png", "title": "Grove boar: face close-ups",
               "note": "rest face front and 3/4; Windup's end (glare), Crash's end and Stunned (crossed, swimming eyes, "
                       "slack jaw, tongue out)",
               "cols": 5, "cell": [340, 340],
               "cells": [cell(lab, p, t) for lab in LABELS for p, t in
                         [("face_front.png", "rest, front"), ("face_q34.png", "rest, 3/4"),
                          ("poseface_Windup_100.png", "Windup end"), ("poseface_Crash_100.png", "Crash end"),
                          ("poseface_Stunned_025.png", "Stunned")]]})
keys = [("pose_Idle_025.png", "Idle"), ("pose_Windup_100.png", "Windup (end)"), ("pose_Charge_025.png", "Charge"),
        ("pose_Crash_025.png", "Crash (impact)"), ("pose_Crash_100.png", "Crash (stagger)"),
        ("pose_Stunned_025.png", "Stunned (a)"), ("pose_Stunned_075.png", "Stunned (b)"),
        ("pose_Defeated_100.png", "Defeated")]
sheets.append({"out": f"{out}/poses.png", "title": "Grove boar: key frames of every clip, before and after",
               "cols": 8, "cell": [300, 300],
               "cells": [cell(lab, p, t) for lab in LABELS for p, t in keys]})
sheets.append({"out": f"{out}/before_after.png", "title": "Grove boar: before and after",
               "cols": 4, "cell": [400, 400],
               "cells": [cell(lab, p, t) for lab in LABELS for p, t in
                         [("turn_q34.png", "3/4"), ("turn_top.png", "top"), ("pose_Crash_025.png", "Crash"),
                          ("pose_Stunned_075.png", "Stunned")]]})
sheets.append({"out": f"{out}/index.png", "title": "Grove boar redesign: review (2026-12-10)", "cols": 2,
               "cell": [900, 560],
               "cells": [{"img": s["out"], "label": os.path.basename(s["out"])} for s in sheets]})
json.dump(sheets, sys.stdout, indent=1)
