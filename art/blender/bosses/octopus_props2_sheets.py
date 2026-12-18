"""Writes the review-sheet spec for octopus_props2_review.py's renders:

    python3 art/blender/bosses/octopus_props2_sheets.py <review_dir> > /tmp/props2_sheets.json
    blender -b --python art/blender/review_sheet.py -- /tmp/props2_sheets.json

<review_dir>/renders/{grab_wrap,putter,match}/*.png -> <review_dir>/*.png and index.png.
"""
import json
import os
import sys

out = os.path.abspath(sys.argv[1])
R = os.path.join(out, "renders")


def img(*p):
    return os.path.join(R, *p)


TURN = [("turn_front.png", "front"), ("turn_q34.png", "3/4"), ("turn_side.png", "side"), ("turn_back.png", "back"),
        ("turn_top.png", "top"), ("turn_game.png", "match angle (52 deg)"), ("turn_game_q.png", "match angle, turned 40")]
sheets = []
for prop, title in (("grab_wrap", "Grab wrap"), ("putter", "Putter")):
    cells = [{"img": img(prop, p), "label": f"{title}: {t}"} for p, t in TURN]
    if prop == "putter":
        cells += [{"img": img(prop, "grip.png"), "label": "Putter: the tentacle tip on the grip"},
                  {"img": img(prop, "head.png"), "label": "Putter: the blade (face -Z, sight line on top)"},
                  {"img": img(prop, "turn_q34_notip.png"), "label": "Putter: `tip` hidden"}]
    sheets.append({"out": f"{out}/{prop}_turntable.png", "title": f"{title}: turntable",
                   "note": {"grab_wrap": "2.25 turns round a 1.7 m clear core, suckers inward; `stub` (1.0 m, along -Z) "
                                         "leaves on the coil's -X side. Origin: on the axis at the held Fighter's feet",
                            "putter": "3.0 m, grip top at the origin, shaft -Y, face -Z, toe -X; the iron's palette; "
                                      "`tip` = the octopus's tentacle tip round the grip (hideable)"}[prop],
                   "cols": 5, "cell": [320, 320], "cells": cells})
sheets.append({"out": f"{out}/grab_wrap_held.png", "title": "Grab wrap round real Fighters (their game size), match angle",
               "note": "built at scale 1 for the big Fighters; 'small' = the whole GrabWrap scaled 0.7 (stub length / 0.7)",
               "cols": 4, "cell": [360, 360],
               "cells": [c for a in ("panda", "bear", "elephant", "tiger", "mouse", "frog", "mouse_small", "frog_small")
                         for c in ({"img": img("grab_wrap", f"hold_{a}.png"), "label": f"Grab wrap + {a.replace('_small', ' (wrap x0.7)').title()}"},
                                   {"img": img("grab_wrap", f"hold_{a}_side.png"), "label": "side"})]})
sheets.append({"out": f"{out}/clips.png", "title": "Clips: Squeeze (grab wrap, 1.0 s loop) and Putt (putter, 1.25 s)",
               "note": "Squeeze: tightens 0-30%, strains, relaxes; scaled about the stub's origin so the stub never moves. "
                       "Putt (from the side): take-back, impact at frame 17 (0.71 s), follow-through, back to address",
               "cols": 5, "cell": [320, 320],
               "cells": [{"img": img("grab_wrap", f"clip_Squeeze_{i}.png"), "label": f"Squeeze {i * 25}%"} for i in range(5)]
               + [{"img": img("putter", f"clip_Putt_{i}.png"), "label": f"Putt {l}"} for i, l in
                  enumerate(("0% address", "40% top of take-back", "57% impact", "70% follow-through", "100% address"))]
               + [{"img": img("grab_wrap", "hold_tiger_squeeze.png"), "label": "Squeeze 40% round the Tiger"},
                  {"img": img("grab_wrap", "stub_4m.png"), "label": "the stub stretched to 4 m (scale Z 4)"}]})
sheets.append({"out": f"{out}/match_camera.png", "title": "At the boss camera (1.5 x (0,17,13), fov 50), real distance",
               "note": "a Panda held 0.5 m up near the stern, the stub stretched to the rail; the putter (mid-Putt) "
                       "by the octopus; Tiger, Rabbit for scale. Right: a fov-18 zoom of the stern",
               "cols": 2, "cell": [760, 428],
               "cells": [{"img": img("match", "match.png"), "label": "match camera"},
                         {"img": img("match", "zoom_stern.png"), "label": "zoom: the stern"}]})
sheets.append({"out": f"{out}/index.png", "title": "Giant Octopus props: grab wrap and putter, model review (2026-12-18)",
               "cols": 3, "cell": [640, 420],
               "cells": [{"img": s["out"], "label": os.path.basename(s["out"])} for s in sheets]})
json.dump(sheets, sys.stdout, indent=1)
