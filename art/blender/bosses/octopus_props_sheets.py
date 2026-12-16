"""Writes the review-sheet spec for octopus_props_review.py's renders (and the octopus's
travel clips from octopus_review.py --only clips):

    python3 art/blender/bosses/octopus_props_sheets.py <review_dir> > /tmp/props_sheets.json
    blender -b --python art/blender/review_sheet.py -- /tmp/props_sheets.json

<review_dir>/renders/<prop>/*.png, renders/match/*.png, renders/octopus/*.png
    -> <review_dir>/*.png and index.png.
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
TURN = [("turn_front.png", "front"), ("turn_q34.png", "3/4"), ("turn_side.png", "side"),
        ("turn_back.png", "back"), ("turn_top.png", "top")]


def img(*p):
    return os.path.join(R, *p)


sheets = []
turn_cells = []
for prop in NAMES:
    turn_cells += [{"img": img(prop, p), "label": f"{NAMES[prop]}: {t}"} for p, t in TURN]
sheets.append({"out": f"{out}/turntables.png", "title": "Octopus fight props, round 2: turntables",
               "note": "one row per prop: front, 3/4, side, back, top, on a patch of deck. "
                       "Crab in Carry; sailor, gull at rest; the barrel rests on its side (axis X)",
               "cols": 5, "cell": [340, 340], "cells": turn_cells})
sheets.append({"out": f"{out}/faces.png", "title": "Faces: the caddy crab and the sailor",
               "cols": 2, "cell": [520, 520],
               "cells": [{"img": img("crab", "face.png"), "label": "Caddy crab (Carry)"},
                         {"img": img("sailor", "face.png"), "label": "Sailor (rest)"}]})
for prop, clips in CLIPS.items():
    cells = []
    for c in clips:
        cells += [{"img": img(prop, f"clip_{c}_{i}.png"), "label": f"{NAMES[prop]}: {c} {i * 25}%"} for i in range(5)]
    sheets.append({"out": f"{out}/clips_{prop}.png", "title": f"{NAMES[prop]}: clips, five frames each",
                   "note": {"crab": "Scuttle (claws in front; hide `club`), Carry, Launched (spins, flails, eyes pop), "
                                    "Deliver (the hand-off at 58%, frame 14)",
                            "sailor": "Cower (sat, hands on the hat, trembling), Flee (on the spot, looking back), Cheer (hops)",
                            "gull": "Fly (two flaps and a glide), Scatter (frantic, climbing)"}[prop],
                   "cols": 5, "cell": [300, 300], "cells": cells})
sheets.append({"out": f"{out}/match_camera.png",
               "title": "On the Drifting Junk at the boss camera (1.5 x (0,17,13), fov 50), real distance",
               "note": "before (no props) and after: crabs carrying clubs along the rail and one launched, a barrel teed up "
                       "at the stern and one rolling, crates (one loose, lashing hidden), sailors cowering behind the mast "
                       "and a crate, fleeing and cheering, gulls, two lanterns hung on the mast; Tiger, Panda, Rabbit for scale",
               "cols": 2, "cell": [760, 428],
               "cells": [{"img": img("match", "match_before.png"), "label": "before: the deck today"},
                         {"img": img("match", "match_after.png"), "label": "after: with the props"},
                         {"img": img("match", "match_near.png"), "label": "the closer 1.25x camera"},
                         {"img": img("match", "zoom_stern.png"), "label": "zoom (fov 20): the stern, tee and crabs"},
                         {"img": img("match", "zoom_mast.png"), "label": "zoom: mast, crate, sailors, lanterns"},
                         {"img": img("match", "zoom_bow.png"), "label": "zoom: bow side, fleeing and cheering"}]})
TRAVEL = ["Sink", "Slither", "Rise"]
if os.path.isdir(img("octopus")):
    cells = []
    for c in TRAVEL:
        cells += [{"img": img("octopus", f"clip_{c}_{i}.png"), "label": f"{c} {i * 25}%: from the deck"} for i in range(5)]
        cells += [{"img": img("octopus", f"clipbody_{c}_{i}.png"), "label": f"{c} {i * 25}%: from outboard"} for i in range(5)]
    sheets.append({"out": f"{out}/octopus_travel.png",
                   "title": "Master Eight-Iron: new tentacle clips Sink, Slither, Rise (tentacle_1)",
                   "note": "Sink 18 frames (lets go, a flick, slides down outboard); Slither 24 (loop, undulating along the hull "
                           "at the waterline, the tip breaks the surface around 50%); Rise 22 (bursts up, the grip slaps the rail "
                           "at frame 12 = 55%, settles into Idle). Sea at the game's y -1.4",
                   "cols": 5, "cell": [300, 300], "cells": cells})
    others = ["Idle", "Heave", "Ink", "Regrip", "Stunned", "Rage"]
    cells = []
    for c in others:
        cells += [{"img": img("octopus", f"clip_{c}_{i}.png"), "label": f"{c} {i * 25}%"} for i in range(5)]
    sheets.append({"out": f"{out}/octopus_alive.png",
                   "title": "Master Eight-Iron: existing clips made more alive (tentacle_1 from the deck)",
                   "note": "a sway rolling up each tentacle in Idle, Heave, Ink, Regrip, Stunned, Rage; Heave, Ink and Regrip "
                           "now start and end in Idle's held pose instead of the straight rest pose. Lengths and timings unchanged",
                   "cols": 5, "cell": [300, 300], "cells": cells})
sheets.append({"out": f"{out}/index.png", "title": "Octopus fight, round 2: props and tentacle travel, model review (2026-12-11)",
               "cols": 3, "cell": [640, 420],
               "cells": [{"img": s["out"], "label": os.path.basename(s["out"])} for s in sheets]})
json.dump(sheets, sys.stdout, indent=1)
