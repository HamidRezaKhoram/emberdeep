#!/usr/bin/env python3
"""Draw the intent icons (ROADMAP 0.9.0 T3) into game/art/ui/intents/<name>.png.

Original art, drawn here from simple shapes (no icon pack, no third-party picture): one
line style like the action bar's (DESIGN_NOTES 9.3 "Icons"): drawn at 64 px, a dark outline
and one light fill, readable as a silhouette at 16-24 px. The map draws them over a foe's
token (scripts/view/intent_icons.gd), which draws the same shapes itself when a file is
missing; the owner may replace any file with their own (found by file name).

    python3 -I scripts/make-intent-icons.py            # (re)draw every icon
    python3 -I scripts/make-intent-icons.py --check    # exit 1 if one is missing

Then import: .tools/godot --headless --path game --import
Needs Pillow (python3 -m pip install pillow).
"""
import math
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEST = os.path.join(ROOT, "game", "art", "ui", "intents")
NAMES = ["strike", "strike_multi", "strike_rider", "shoot", "escape", "advance", "flee", "skip", "tear_free", "search"]

S = 64            # drawn size
INK = (20, 14, 12, 255)        # the outline
FILL = (245, 236, 214, 255)    # the one fill (parchment white): the token's ring gives the colour
LINE = 5                       # outline width at 64 px (2 px at 24)


def _blade(d, cx, cy, ang, length, width, fill=FILL):
    """A straight blade with a crossguard and a pommel, pointing at `ang` (radians, 0 = up)."""
    ux, uy = math.sin(ang), -math.cos(ang)
    px, py = -uy, ux
    tip = (cx + ux * length * 0.55, cy + uy * length * 0.55)
    base = (cx - ux * length * 0.15, cy - uy * length * 0.15)
    w = width / 2
    blade = [(base[0] + px * w, base[1] + py * w), (tip[0] + px * w * 0.4, tip[1] + py * w * 0.4), tip,
             (tip[0] - px * w * 0.4, tip[1] - py * w * 0.4), (base[0] - px * w, base[1] - py * w)]
    d.polygon(blade, fill=INK)
    # the fill, inset from the outline
    sh = 3.0
    inset = [(base[0] + px * (w - sh), base[1] + py * (w - sh)), (tip[0] - ux * sh * 1.6 + px * (w * 0.4 - sh * 0.5), tip[1] - uy * sh * 1.6 + py * (w * 0.4 - sh * 0.5)),
             (tip[0] - ux * sh * 2.2, tip[1] - uy * sh * 2.2),
             (tip[0] - ux * sh * 1.6 - px * (w * 0.4 - sh * 0.5), tip[1] - uy * sh * 1.6 - py * (w * 0.4 - sh * 0.5)), (base[0] - px * (w - sh), base[1] - py * (w - sh))]
    d.polygon(inset, fill=fill)
    g = width * 1.6
    guard = [(base[0] + px * g, base[1] + py * g), (base[0] - px * g, base[1] - py * g)]
    d.line(guard, fill=INK, width=LINE + 5)
    d.line(guard, fill=fill, width=LINE - 1)
    hilt_end = (cx - ux * length * 0.42, cy - uy * length * 0.42)
    d.line([base, hilt_end], fill=INK, width=LINE + 4)
    d.line([base, hilt_end], fill=fill, width=LINE - 2)
    r = width * 0.55
    d.ellipse([hilt_end[0] - r, hilt_end[1] - r, hilt_end[0] + r, hilt_end[1] + r], fill=fill, outline=INK, width=LINE - 1)


def _arrow(d, a, b, head=12, width=6):
    """A thick arrow from a to b with an outline."""
    ang = math.atan2(b[1] - a[1], b[0] - a[0])
    back = (b[0] - math.cos(ang) * head, b[1] - math.sin(ang) * head)
    d.line([a, back], fill=INK, width=width + 6)
    left = (back[0] + math.cos(ang + math.pi / 2) * head * 0.8, back[1] + math.sin(ang + math.pi / 2) * head * 0.8)
    right = (back[0] + math.cos(ang - math.pi / 2) * head * 0.8, back[1] + math.sin(ang - math.pi / 2) * head * 0.8)
    d.polygon([b, left, right], fill=FILL, outline=INK, width=LINE - 1)
    d.line([a, back], fill=FILL, width=width)


def draw(name):
    from PIL import Image, ImageDraw
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    c = S / 2
    if name == "strike":
        _blade(d, c + 2, c - 2, math.radians(45), 60, 16)
    elif name == "strike_multi":
        _blade(d, c, c, math.radians(-40), 56, 14)
        _blade(d, c, c, math.radians(40), 56, 14)
    elif name == "strike_rider":
        _blade(d, c - 4, c + 2, math.radians(45), 54, 15)
        # a drop beside the blade: the blow carries something more (a poison, a paralysis)
        d.polygon([(48, 6), (56, 20), (52, 26), (44, 26), (40, 20)], fill=FILL, outline=INK, width=LINE - 1)
    elif name == "shoot":
        # a bow (an arc and its string) with an arrow nocked, pointing right
        d.arc([8, 6, 40, 58], start=270, end=90, fill=INK, width=LINE + 6)
        d.arc([8, 6, 40, 58], start=270, end=90, fill=FILL, width=LINE)
        d.line([(24, 8), (24, 56)], fill=INK, width=3)
        _arrow(d, (14, 32), (58, 32), head=12, width=4)
    elif name == "escape":
        # a curved step away, then the arrow it shoots: an arc ending in an arrowhead
        d.arc([6, 10, 50, 54], start=110, end=250, fill=INK, width=LINE + 6)
        d.arc([6, 10, 50, 54], start=110, end=250, fill=FILL, width=LINE)
        _arrow(d, (22, 32), (60, 32), head=11, width=4)
    elif name == "advance":
        # two chevrons: closing in
        for x0 in (10, 30):
            pts = [(x0, 14), (x0 + 16, 32), (x0, 50)]
            d.line(pts, fill=INK, width=LINE + 9, joint="curve")
            d.line(pts, fill=FILL, width=LINE + 1, joint="curve")
    elif name == "flee":
        # an arrow away with a broken tail: running from something
        _arrow(d, (40, 32), (6, 32), head=13, width=6)
        for y in (20, 44):
            d.line([(46, y), (60, y)], fill=INK, width=LINE + 4)
            d.line([(46, y), (60, y)], fill=FILL, width=LINE - 2)
    elif name == "skip":
        # a ring with a bar through it: no action this turn
        d.ellipse([8, 8, 56, 56], outline=INK, width=LINE + 8)
        d.ellipse([8, 8, 56, 56], outline=FILL, width=LINE)
        d.line([(17, 47), (47, 17)], fill=INK, width=LINE + 8)
        d.line([(17, 47), (47, 17)], fill=FILL, width=LINE)
    elif name == "tear_free":
        # a web: spokes and a ring, one strand snapped
        for k in range(6):
            a = math.radians(k * 60 + 15)
            end = (c + math.cos(a) * 28, c + math.sin(a) * 28)
            d.line([(c, c), end], fill=INK, width=LINE + 3)
            d.line([(c, c), end], fill=FILL, width=LINE - 2)
        for r in (9, 18):
            d.ellipse([c - r, c - r, c + r, c + r], outline=INK, width=LINE + 3)
            d.ellipse([c - r, c - r, c + r, c + r], outline=FILL, width=LINE - 2)
        d.line([(44, 10), (58, 4)], fill=INK, width=LINE + 3)
        d.line([(44, 10), (58, 4)], fill=FILL, width=LINE - 2)
    elif name == "search":
        # an open eye with a question mark's dot: looking for you
        d.chord([4, 16, 60, 56], start=180, end=360, fill=FILL, outline=INK, width=LINE)
        d.chord([4, 8, 60, 48], start=0, end=180, fill=FILL, outline=INK, width=LINE)
        d.ellipse([22, 20, 42, 40], fill=INK)
        d.ellipse([28, 24, 34, 30], fill=FILL)
    return img


def main():
    os.makedirs(DEST, exist_ok=True)
    if "--check" in sys.argv:
        missing = [n for n in NAMES if not os.path.exists(os.path.join(DEST, n + ".png"))]
        print("missing: %s" % ", ".join(missing) if missing else "all %d intent icons present" % len(NAMES))
        return 1 if missing else 0
    for n in NAMES:
        path = os.path.join(DEST, n + ".png")
        draw(n).save(path)
        print("wrote %s" % os.path.relpath(path, ROOT))
    return 0


if __name__ == "__main__":
    sys.exit(main())
