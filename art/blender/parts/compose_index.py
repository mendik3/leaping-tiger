"""Contact sheet of a review folder's sheets:
    blender -b --python art/blender/parts/compose_index.py -- <review dir> tiger,monkey,crane,kangaroo
One row per fighter: club turnaround, accessory close-up, on the model, match camera."""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import parts_common as P  # noqa: E402

a = sys.argv[sys.argv.index("--") + 1:]
d, animals = a[0], a[1].split(",")
paths = []
for an in animals:
    for k in ("1_club_turnaround", "2_accessory_closeup", "3_on_model", "4_match_camera"):
        paths.append(os.path.join(d, f"{an}_{k}.png"))
P.sheet(paths, 4, os.path.join(d, "index.png"), cell=(560, 600))
