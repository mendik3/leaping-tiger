"""Round 6 review sheets (the tongue, the triangle trim) from octopus_v6_shot.gd's in-engine shots:

    python3 art/blender/bosses/octopus_v6_sheets.py <review_dir> > /tmp/s.json
    blender -b --python art/blender/review_sheet.py -- /tmp/s.json
"""
import json
import os
import sys

out = os.path.abspath(sys.argv[1])
E = os.path.join(out, "renders", "engine")
NAME = {"before": "BEFORE (v5, 48,354 tris)", "after": "AFTER (v6, 41,122 tris)"}


def pair(tag, text):
    return [{"img": os.path.join(E, f"{lab}_{tag}.png"), "label": f"{NAME[lab]}: {text}"} for lab in ("before", "after")]


sheets = [
    {"out": f"{out}/match_camera.png", "cols": 2, "cell": [768, 432],
     "title": "Master Eight-Iron at the boss camera (52 deg down), before | after: the trim",
     "note": "suckers are domes now (the buried half of each sphere gone), club rims one capless loop; Tiger, Panda, Rabbit for scale",
     "cells": pair("boss_camera", "boss camera, Idle") + pair("zoom_octopus", "zoom on the stern")
              + pair("zoom_club", "zoom on a held club and its suckers")},
    {"out": f"{out}/tongue.png", "cols": 2, "cell": [768, 432],
     "title": "The tongue (v6): Stunned clip + TongueLoll / TongueOut on a second player, before | after",
     "note": "before = the model alone (the game hangs a code tongue there); the game's own flop adds more head roll",
     "cells": pair("stunned_camera", "Stunned, boss camera") + pair("stunned_face", "Stunned, TongueLoll 0 s")
              + pair("stunned_face_b", "Stunned, TongueLoll 1.1 s (swung)") + pair("tongue_half", "TongueOut held at 0.25 s (sliding out)")
              + pair("tongue_side", "from the side: clear of the deck")},
]
sheets.append({"out": f"{out}/index.png", "cols": 2, "cell": [800, 500],
               "title": "Master Eight-Iron, round 6: a modelled tongue, 7.2k fewer triangles (2026-12-19)",
               "cells": [{"img": s["out"], "label": os.path.basename(s["out"])} for s in sheets]})
print(json.dumps(sheets))
