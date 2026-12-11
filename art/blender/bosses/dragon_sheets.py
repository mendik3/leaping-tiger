"""Writes the review-sheet spec for the renders made by dragon_review.py:

    python3 art/blender/bosses/dragon_sheets.py <review_dir> > /tmp/dragon_sheets.json
    blender -b --python art/blender/review_sheet.py -- /tmp/dragon_sheets.json

<review_dir>/renders/{jade,imperial}/*.png -> <review_dir>/*.png and index.png.
"""
import json
import os
import sys

out = os.path.abspath(sys.argv[1])
R = os.path.join(out, "renders")
DATE = os.path.basename(out)[:10] if os.path.basename(out)[:2] == "20" else os.path.basename(os.path.dirname(out))[:10] + ", " + os.path.basename(out)
NAMES = {"jade": "A jade (spec)", "imperial": "B imperial teal"}
LABELS = [lab for lab in ("jade", "imperial") if os.path.isdir(os.path.join(R, lab))]
CLIPS = ["Idle", "Laugh", "DiveWindup", "Dive", "Crash", "Stunned", "Liftoff", "Sulk", "Bolt", "Rage", "Defeated"]
TITLE = "Lady Lung, the Pearl Dragon"


def cell(label, png, text):
    return {"img": os.path.join(R, label, png), "label": f"{NAMES[label]}: {text}"}


sheets = []
turn = [("turn_front.png", "front"), ("turn_q34.png", "3/4"), ("turn_side.png", "side"), ("turn_back.png", "back"),
        ("turn_top.png", "top"), ("head_q34.png", "head 3/4"), ("head_side.png", "head side"), ("head_top.png", "head from above")]
sheets.append({"out": f"{out}/turntable.png",
               "title": f"{TITLE}: turntable (body laid on a flying S-curve, Idle, the Pearl in her right fore claw)",
               "note": "rows: " + ", ".join(NAMES[lab] for lab in LABELS),
               "cols": 4, "cell": [400, 400],
               "cells": [cell(lab, p, t) for lab in LABELS for p, t in turn]})
sheets.append({"out": f"{out}/match_camera.png",
               "title": f"{TITLE} over the Sea of Clouds: the boss camera (1.6 x (0,17,13), fov 50) at real distance",
               "note": "Tiger, Panda and Rabbit on the main floor (radius 16) for scale; the body laid along sample paths as the client would. "
                       "Flying with the Pearl, DiveWindup at a Pearl on the floor, Dive, Laugh, Bolt, Defeated (curled), the crashed bridge",
               "cols": 4, "cell": [480, 270],
               "cells": [cell(lab, p, t) for lab in LABELS for p, t in
                         [("match_fly.png", "flying (Idle)"), ("match_windup.png", "DiveWindup"), ("match_dive.png", "Dive"),
                          ("match_laugh.png", "Laugh"), ("match_bolt.png", "Bolt"), ("match_defeated.png", "Defeated (curled)"),
                          ("match_bridge.png", "crashed: the bridge")]]})
sheets.append({"out": f"{out}/bridge.png",
               "title": f"{TITLE}: the bridge (Stunned): her back is floor",
               "note": "head on drift_0 past the rim, the body straight over the void and across the main floor, the back's top 6 cm over y = 0. "
                       "The gold back with its collar bands reads as planks, the flame fins as its rails; the head lifts onto its cheek (Stunned)",
               "cols": 3, "cell": [600, 340],
               "cells": [cell(LABELS[0], p, t) for p, t in
                         [("match_bridge.png", "boss camera"), ("match_bridge_near.png", "closer, from the floor's edge"),
                          ("bridge_top.png", "straight down over the rim"), ("bridge_side.png", "from the side"),
                          ("bridge_head.png", "the head on the drifting cloud")]]})
faces = [("face_rest.png", "rest"), ("face_front.png", "front"), ("face_blink.png", "Idle blink"), ("face_laugh.png", "Laugh"),
         ("face_sulk.png", "Sulk"), ("face_windup.png", "DiveWindup"), ("face_crash.png", "Crash"), ("face_stunned.png", "Stunned"),
         ("face_rage.png", "Rage"), ("face_bolt.png", "Bolt"), ("face_defeated.png", "Defeated")]
sheets.append({"out": f"{out}/face.png", "title": f"{TITLE}: face and expressions",
               "note": "vain and playful: half-lidded with long lashes and blush at rest, head thrown back to laugh, "
                       "chin up and eyes shut in a Sulk, a cat's wiggle in DiveWindup, propped on her cheek when Stunned",
               "cols": 6, "cell": [300, 300],
               "cells": [cell(lab, p, t) for lab in LABELS for p, t in faces]})
for group, clips in (("a", CLIPS[:6]), ("b", CLIPS[6:])):
    cells = []
    for c in clips:
        cells += [cell(LABELS[0], f"clip_{c}_{i}.png", f"{c} {i*25}%") for i in range(5)]
    sheets.append({"out": f"{out}/clips_{group}.png",
                   "title": f"{TITLE}: clip strips ({', '.join(clips)}), five frames each",
                   "note": "the clips move the head, jaw, lids, brows, mane, whiskers and legs; the body stays on its path "
                           "(here a fixed S-curve), the client moves it",
                   "cols": 5, "cell": [300, 300], "cells": cells})
sheets.append({"out": f"{out}/pearl.png", "title": "The Pearl (dragon_pearl.glb, radius 0.65 like the Gong Golf ball)",
               "note": "a soft glow with a pink-to-blue lustre and a halo of flame wisps (node 'flames'); the glitch node: "
                       "terminal green with pixel glyphs, hidden at import, shown for a flicker; in her right fore claw (claw_pearl)",
               "cols": 4, "cell": [400, 400],
               "cells": [cell(LABELS[0], p, t) for p, t in
                         [("pearl.png", "the Pearl"), ("pearl_top.png", "from above"), ("pearl_glitch.png", "glitch flicker"),
                          ("pearl_claw.png", "held (claw_pearl)")]]})
sheets.append({"out": f"{out}/arena.png", "title": "The Sea of Clouds (cloud_sea): main floor and drifting clouds",
               "note": "floor.glb: packed cloud, radius 16, scalloped edge, xiangyun curls drawn on it; the rim is two rings of 12 "
                       "sectors (13-14.5, 14.5-16) that crumble away. drift_0..2 (radius 4, 3.4, 3): placed here only for the review",
               "cols": 2, "cell": [700, 420],
               "cells": [cell(LABELS[0], "arena_top.png", "from above"), cell(LABELS[0], "arena_q34.png", "3/4"),
                         cell(LABELS[0], "arena_edge.png", "the rim up close"), cell(LABELS[0], "arena_match.png", "boss camera")]})
ONLY = os.environ.get("DRAGON_SHEETS")
if ONLY:
    sheets = [s for s in sheets if os.path.basename(s["out"])[:-4] in ONLY.split(",")]
sheets.append({"out": f"{out}/index.png", "title": f"{TITLE}, the Pearl and the Sea of Clouds: model review ({DATE})",
               "cols": 3, "cell": [700, 460],
               "cells": [{"img": s["out"], "label": os.path.basename(s["out"])} for s in sheets]})
json.dump(sheets, sys.stdout, indent=1)
