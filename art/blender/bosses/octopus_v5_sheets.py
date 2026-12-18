"""Before/after review sheets for the round-5 face pass (octopus_review.py renders of the old
and new glb as labels "before" and "after", plus in-game screenshots in renders/ingame):

    python3 art/blender/bosses/octopus_v5_sheets.py <review_dir> > /tmp/s.json
    blender -b --python art/blender/review_sheet.py -- /tmp/s.json
"""
import json
import os
import sys

out = os.path.abspath(sys.argv[1])
R = os.path.join(out, "renders")
NAME = {"before": "BEFORE (round 4)", "after": "AFTER (round 5)"}


def pair(png, text, labels=("before", "after")):
    return [{"img": os.path.join(R, lab, png), "label": f"{NAME[lab]}: {text}"} for lab in labels]


sheets = []
match = [("match_near.png", "boss camera 1.25x"), ("match_idle.png", "1.5x, Idle"), ("match_zoom.png", "zoom on the stern"),
         ("match_swing.png", "Swing (impact)"), ("match_heave.png", "Heave"), ("match_stunned.png", "Stunned")]
sheets.append({"out": f"{out}/match_camera.png", "cols": 2, "cell": [640, 360],
               "title": "Master Eight-Iron: the boss camera, before | after",
               "note": "Blender stand-in of the game camera ((0,17,13) x 1.25..1.5, fov 50), Tiger, Panda, Rabbit for scale",
               "cells": [c for p, t in match for c in pair(p, t)]})
ing = os.path.join(R, "ingame")
shots = [("wave_warn", "Round 1, wave warning"), ("practice", "practice swing"), ("swing", "Swing"), ("stunned", "Stunned")]
cells = []
for tag, text in shots:
    for lab in ("before", "after"):
        f = os.path.join(ing, f"{lab}_{tag}.png")
        if os.path.exists(f):
            cells.append({"img": f, "label": f"{NAME[lab]}: in game, {text}"})
sheets.append({"out": f"{out}/in_game.png", "cols": 2, "cell": [768, 432],
               "title": "Master Eight-Iron in a real bot fight (boss_rush, octopus): before | after",
               "note": "the crown sits much lower (fully clearing the bar needs a smaller OCTOPUS_CAMERA_BIAS); the face reads. The after Stunned shot is from the first fight (new face, old clubs and tentacles)",
               "cells": cells})
cl = os.path.join(R, "clubs")
sheets.append({"out": f"{out}/clubs_tentacles.png", "cols": 2, "cell": [768, 430],
               "title": "Clubs and tentacles in Godot (octopus_engine_shot.gd): before | after",
               "note": "before = the new face with the old white clubs and plain tentacles; after = chunky rimmed iron heads, "
                       "ink shafts, jade grips; lighter belly, cupped suckers, curled tips",
               "cells": [{"img": os.path.join(cl, f"{lab}_{t}.png"), "label": ("FACE ONLY (old clubs, tentacles)" if lab == "before" else NAME[lab]) + f": {txt}"}
                         for t, txt in (("stern", "the stern rail"), ("mast", "loose club and crab's club"),
                                        ("boss", "boss camera")) for lab in ("before", "after")]})
turn = [("turn_front.png", "front"), ("turn_q34.png", "3/4"), ("turn_side.png", "side"), ("turn_back.png", "back"),
        ("turn_top.png", "top")]
sheets.append({"out": f"{out}/turntable.png", "cols": 5, "cell": [380, 380],
               "title": "Master Eight-Iron: turntable at the stern rail (rows: before, after)",
               "cells": [c for lab in ("before", "after") for p, t in turn for c in pair(p, t, (lab,))]})
face = [("face_front.png", "rest"), ("face_q34.png", "rest 3/4"), ("face_tsk.png", "tsk"), ("face_clash.png", "Clash"),
        ("face_heave.png", "Heave"), ("face_rage.png", "Rage"), ("face_stunned.png", "Stunned")]
sheets.append({"out": f"{out}/face.png", "cols": 7, "cell": [300, 300],
               "title": "Master Eight-Iron: face close-ups and expressions (rows: before, after)",
               "note": "same fixed close-up cameras both rows: the new face is bigger, so it overfills them",
               "cells": [c for lab in ("before", "after") for p, t in face for c in pair(p, t, (lab,))]})
sheets.append({"out": f"{out}/index.png", "cols": 2, "cell": [800, 500],
               "title": "Master Eight-Iron, the Giant Octopus: round 5, face from the game camera (2026-12-18)",
               "cells": [{"img": s["out"], "label": os.path.basename(s["out"])} for s in sheets]})
json.dump(sheets, sys.stdout, indent=1)
