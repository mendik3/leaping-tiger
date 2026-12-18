"""Lays dragon_shots_review.py's renders out in labelled sheets (system Python + PIL):

    python art/blender/bosses/dragon_shots_sheets.py <render_dir> <review_dir> [<pearl_render_dir>]
"""
import os
import sys
from PIL import Image, ImageDraw, ImageFont

SRC, DST = sys.argv[1], sys.argv[2]
os.makedirs(DST, exist_ok=True)
PAPER, INK = (244, 228, 193), (26, 18, 13)


def font(n):
    for f in ("C:/Windows/Fonts/segoeuib.ttf", "C:/Windows/Fonts/arial.ttf"):
        if os.path.exists(f):
            return ImageFont.truetype(f, n)
    return ImageFont.load_default()


def sheet(out, title, note, rows, cell=420):
    cols = max(len(r) for r in rows)
    W, H = cols * cell + 40, 110 + len(rows) * (cell + 40) + 20
    im = Image.new("RGB", (W, H), PAPER)
    dr = ImageDraw.Draw(im)
    dr.text((20, 14), title, fill=INK, font=font(38))
    dr.text((20, 62), note, fill=INK, font=font(20))
    for ri, row in enumerate(rows):
        for ci, (name, label) in enumerate(row):
            if name is None:
                continue
            x, y = 20 + ci * cell, 110 + ri * (cell + 40)
            t = Image.open(os.path.join(SRC, name + ".png")).convert("RGB")
            t.thumbnail((cell - 10, cell - 10))
            im.paste(t, (x, y))
            dr.text((x, y + cell - 6), label, fill=INK, font=font(22))
    im.save(os.path.join(DST, out))
    return im


S = []
S.append(sheet("01_pearl_bolt.png", "Pearl bolt: before / after",
    "round 2: a full fire wrapping the pearl - 10 tongues flaring round its sides and 3 trailing (+Z), gold core > orange > vermilion > deep red, emissive gold licks; 3 flicker frames. r = 0.4 m",
    [[("bolt_before_3q", "BEFORE 3/4"), ("bolt_before_side", "BEFORE side"), ("bolt_before_top", "BEFORE top (match cam)"), (None, ""), (None, "")],
     [("bolt_after_3q", "AFTER 3/4"), ("bolt_after_side", "AFTER side"), ("bolt_after_top", "AFTER top (match cam)"),
      ("bolt_after_front", "AFTER front"), ("bolt_after_back", "AFTER back")],
     [("bolt_frame0_3q", "flicker frame 0"), ("bolt_frame1_3q", "flicker frame 1"), ("bolt_frame2_3q", "flicker frame 2"),
      ("bolt_frame1_top", "frame 1 top"), ("bolt_frame2_top", "frame 2 top")]]))
S.append(sheet("02_imp_orb.png", "Thunder imp lightning orb: before / after",
    "after: faceted near-black indigo core cracked violet, 8 jagged electric-violet arms with cyan sparks, zigzag ring, short jagged trail (+Z). r = 0.35 m",
    [[("orb_before_3q", "BEFORE 3/4"), ("orb_before_side", "BEFORE side"), ("orb_before_top", "BEFORE top (match cam)"), (None, ""), (None, "")],
     [("orb_after_3q", "AFTER 3/4"), ("orb_after_side", "AFTER side"), ("orb_after_top", "AFTER top (match cam)"),
      ("orb_after_front", "AFTER front"), ("orb_after_back", "AFTER back")]]))
S.append(sheet("03_cloud_wave.png", "Cloud wave (new): three 2 m segments tiled",
    "slate-indigo storm puffs over a dark skirt, glowing jade crest and ruyi cloud-scroll spirals, pale-jade foam, gold sparks, ink rim. 1 m tall, rolls toward -Z",
    [[("wave_3q", "3/4"), ("wave_front", "front (rolling toward camera)"), ("wave_side", "side (end on)")],
     [("wave_back", "back"), ("wave_top", "top (match cam)"), (None, "")]]))
S.append(sheet("04_match_view.png", "At the match camera, beside two Fighters, on white cloud",
    "before: the old unshaded pink bolts and yellow orbs (no wave existed). after: two Pearl bolts, three imp orbs, a 12 m Cloud wave line",
    [[("match_before", "BEFORE"), ("match_after", "AFTER")]], cell=860))
if len(sys.argv) > 3:      # the Pearl's fire aura (dragon_pearl_review.py renders)
    SRC = sys.argv[3]
    S.append(sheet("05_pearl_aura.png", "The Pearl: flat flame petals + sun-seal  ->  3D fire aura",
        "after: 3 ragged fire walls (white-gold, orange, vermilion-red) open on top, embers, scorched ring + licks. 3 flicker frames",
        [[("pearl_before_3q", "BEFORE 3/4"), ("pearl_before_top", "BEFORE top"), ("pearl_before_match", "BEFORE match cam")],
         [("pearl_after_3q", "AFTER 3/4"), ("pearl_after_top", "AFTER top"), ("pearl_after_match", "AFTER match cam")],
         [("pearl_frame1_3q", "flicker frame 1"), ("pearl_frame2_3q", "flicker frame 2"), ("pearl_after_side", "AFTER side")]], cell=520))
# index: the four sheets in a column, scaled down
w = 1600
th = [s.resize((w, int(s.height * w / s.width))) for s in S]
idx = Image.new("RGB", (w, sum(t.height for t in th) + 10 * len(th)), PAPER)
y = 0
for t in th:
    idx.paste(t, (0, y)); y += t.height + 10
idx.save(os.path.join(DST, "index.png"))
print("sheets in", DST)
