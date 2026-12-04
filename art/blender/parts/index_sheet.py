"""Composes index.png for a review folder from the four light fighters' panels.

    blender -b --python art/blender/parts/index_sheet.py -- <review dir>

Run after each fighter's build_parts.py --render into the same folder. Per row:
on the stand-in (3/4), the first close-up, the Club (3/4), and the match camera's
pixels (facing the camera, 2x).
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import acc_kit as A  # noqa: E402,F401
import review as V  # noqa: E402

d = sys.argv[sys.argv.index("--") + 1]
p = os.path.join(d, "panels")
rows = []
for an in ("rabbit", "mouse", "frog", "duck"):
    body = V.scale_to(V.load(os.path.join(p, f"{an}_body_34.png")), 450)
    close = V.scale_to(V.load(os.path.join(p, f"{an}_close_0.png")), 500)
    club = V.scale_to(V.load(os.path.join(p, f"{an}_club_34.png")), 857)
    m = V.load(os.path.join(p, f"{an}_match_0.png"))
    h, w, _ = m.shape
    crop = V.blow_up(V.crop(m, w // 2, h // 2 + 10, 150, 200), 2)
    rows.append([body, close, club, crop])
if os.path.exists(os.path.join(p, "duck_canopy_top.png")):
    rows[-1].append(V.scale_to(V.load(os.path.join(p, "duck_canopy_top.png")), 600))
V.sheet(rows, os.path.join(d, "index.png"))
