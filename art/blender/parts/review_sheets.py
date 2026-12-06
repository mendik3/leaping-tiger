"""Lays render_review.py's renders out as labelled review sheets and an index.png.
Needs Pillow (any Python 3 with it, not Blender's):

    python3 art/blender/parts/review_sheets.py <renders dir> <review dir> <animal>[:<title>] ...
"""

import os
import sys

from PIL import Image, ImageDraw, ImageFont

BG = (238, 233, 224)
INK = (40, 32, 28)


def font(size):
    for p in ("/System/Library/Fonts/Avenir Next.ttc", "/System/Library/Fonts/Helvetica.ttc",
              "/Library/Fonts/Arial.ttf"):
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def sheet(title, panels, cols, cell_w, out, notes=""):
    """panels: [(path, label)]; each scaled to cell_w wide."""
    ims = []
    for path, label in panels:
        if not os.path.exists(path):
            continue
        im = Image.open(path).convert("RGB")
        k = cell_w / im.width
        im = im.resize((cell_w, int(im.height * k)), Image.NEAREST if k > 1.01 else Image.LANCZOS)
        ims.append((im, label))
    rows = [ims[i:i + cols] for i in range(0, len(ims), cols)]
    head = 90 if notes else 64
    heights = [max(im.height for im, _ in r) + 40 for r in rows]
    W = cell_w * cols + 20 * (cols + 1)
    H = head + sum(heights) + 20
    out_im = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(out_im)
    d.text((20, 14), title, fill=INK, font=font(32))
    if notes:
        d.text((20, 56), notes, fill=(110, 96, 86), font=font(20))
    y = head
    for r, hgt in zip(rows, heights):
        x = 20
        for im, label in r:
            out_im.paste(im, (x, y + 34))
            d.text((x + 2, y + 6), label, fill=INK, font=font(22))
            x += cell_w + 20
        y += hgt
    out_im.save(out)
    return out


def main():
    src, dst = sys.argv[1], sys.argv[2]
    os.makedirs(dst, exist_ok=True)
    made = []
    for arg in sys.argv[3:]:
        animal, _, title = arg.partition(":")
        title = title or animal
        f = lambda s: os.path.join(src, f"{animal}_{s}.png")  # noqa: E731
        made.append(sheet(f"{title}: Club turnaround", [
            (f("club_side"), "side"), (f("club_top"), "top"), (f("club_34"), "three-quarter"),
            (f("club_tip"), "far end"), (f("club_grip"), "grip")], 2, 900, os.path.join(dst, f"{animal}_1_club.png")))
        made.append(sheet(f"{title}: accessories close-up", [
            (f("parts_34"), "parts alone, 3/4 front"), (f("parts_back"), "parts alone, 3/4 back"),
            (f("close_front"), "on the body, front"), (f("close_back"), "on the body, back")], 2, 760,
            os.path.join(dst, f"{animal}_2_closeup.png")))
        made.append(sheet(f"{title}: on the model", [
            (f("before_34"), "before (current game model)"), (f("on_front"), "after: front"), (f("on_34"), "after: 3/4"),
            (f("on_side"), "after: side"), (f("on_back34"), "after: 3/4 back"), (f("on_top"), "after: from above")],
            3, 560, os.path.join(dst, f"{animal}_3_on_model.png")))
        made.append(sheet(f"{title}: match camera (CAMERA_POS 0,17,13 / 50 deg / 1280x720, crop shown 2x)",
                          [(f("match"), "left three: before (code model)    right three: after (body + parts + Club)")],
                          1, 1434, os.path.join(dst, f"{animal}_4_match.png")))
    # The index: every sheet, small, four per fighter in a row.
    thumbs = []
    for p in made:
        im = Image.open(p).convert("RGB")
        im.thumbnail((520, 420), Image.LANCZOS)
        thumbs.append((im, os.path.basename(p)))
    cols = 4
    rows = (len(thumbs) + cols - 1) // cols
    W, Hh = cols * 540 + 20, rows * 470 + 80
    idx = Image.new("RGB", (W, Hh), BG)
    d = ImageDraw.Draw(idx)
    d.text((20, 18), "Leaping Tiger heavies: outfit details and Clubs (detail-heavy)", fill=INK, font=font(34))
    for i, (im, name) in enumerate(thumbs):
        x, y = 20 + (i % cols) * 540, 80 + (i // cols) * 470
        idx.paste(im, (x, y + 30))
        d.text((x, y + 4), name, fill=INK, font=font(20))
    idx.save(os.path.join(dst, "index.png"))
    print("sheets:", len(made), "index:", os.path.join(dst, "index.png"))


main()
