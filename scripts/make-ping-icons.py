#!/usr/bin/env python3
"""Draw the ping markers' pictures (ROADMAP 0.10.0 T3) into game/art/ui/pings/<kind>.png and
the action bar's ping button into game/art/ui/actions/ping.png.

Original art from simple shapes, in the action icons' line style (scripts/make-action-icons.py:
drawn large, a dark outline round every shape, one fill from the palette, readable as a
silhouette at 24 px); this script borrows its drawing helpers. The map (scripts/view/pings.gd)
draws each picture inside a ring in the pinger's colour, with the kind in words under it, and
draws a plain stand-in when a file is missing; the owner may replace any file with their own.

    python3 -I scripts/make-ping-icons.py            # (re)draw the five markers and the button
    python3 -I scripts/make-ping-icons.py --check    # exit 1 if one is missing

Then import: .tools/godot --headless --path game --import
Needs Pillow (python3 -m pip install pillow).
"""
import importlib.util
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
DEST = os.path.join(ROOT, "game", "art", "ui", "pings")
BUTTON = os.path.join(ROOT, "game", "art", "ui", "actions", "ping.png")

_spec = importlib.util.spec_from_file_location("action_icons", os.path.join(HERE, "make-action-icons.py"))
ai = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(ai)
P, poly, circle, ring, line, arrow = ai.P, ai.poly, ai.circle, ai.ring, ai.line, ai.arrow


def k_foe(p):
    """This foe: a crosshair over a fang."""
    d = p.layer(ai.RED)
    ring(d, 32, 32, 20, 6)
    for a, b in (((32, 2), (32, 16)), ((32, 48), (32, 62)), ((2, 32), (16, 32)), ((48, 32), (62, 32))):
        line(d, [a, b], 6)
    d = p.layer(ai.PARCH)
    poly(d, [(25, 24), (39, 24), (32, 42)])


def k_open(p):
    """Open here: a door ajar with light through it."""
    d = p.layer(ai.CANDLE)
    poly(d, [(16, 8), (48, 8), (48, 58), (16, 58)])
    d = p.layer(ai.WOOD)
    poly(d, [(16, 8), (34, 14), (34, 62), (16, 58)])
    d = p.layer(ai.PARCH)
    circle(d, 29, 37, 2.5)


def k_go(p):
    """Go here: a pin with an arrow down into it."""
    d = p.layer(ai.SKY)
    d.ellipse([P(12, 44), P(52, 60)], outline=255, width=int(5 * ai.BIG / 64))
    d = p.layer(ai.PARCH)
    arrow(d, (32, 4), (32, 50), w=8, head=16)


def k_help(p):
    """Help me: a raised open hand."""
    d = p.layer(ai.GREEN)
    d.rounded_rectangle([P(18, 30), P(46, 58)], radius=int(8 * ai.BIG / 64), fill=255)
    for x, top in ((20, 12), (27, 6), (34, 6), (41, 12)):
        d.rounded_rectangle([P(x, top), P(x + 6, 36)], radius=int(3 * ai.BIG / 64), fill=255)
    poly(d, [(44, 40), (56, 28), (60, 32), (48, 50)])


def k_careful(p):
    """Careful: a warning triangle with its mark."""
    d = p.layer(ai.GOLD)
    poly(d, [(32, 4), (61, 58), (3, 58)])
    d = p.layer(ai.INK[:3] + (255,))
    line(d, [(32, 21), (32, 33)], 7)
    circle(d, 32, 49, 3.5)


def b_button(p):
    """The action bar's ping: a flag on a pin, with rings."""
    d = p.layer(ai.SKY)
    ring(d, 22, 50, 10, 4)
    d = p.layer(ai.PARCH)
    line(d, [(22, 50), (22, 8)], 5)
    d = p.layer(ai.CANDLE)
    poly(d, [(24, 8), (54, 16), (24, 26)])


KINDS = {"foe": k_foe, "open": k_open, "go": k_go, "help": k_help, "careful": k_careful}


def main():
    os.makedirs(DEST, exist_ok=True)
    if "--check" in sys.argv:
        paths = [os.path.join(DEST, k + ".png") for k in KINDS] + [BUTTON]
        missing = [os.path.relpath(x, ROOT) for x in paths if not os.path.exists(x)]
        print("missing: %s" % ", ".join(missing) if missing else "all %d ping pictures present" % len(paths))
        return 1 if missing else 0
    jobs = [(os.path.join(DEST, k + ".png"), fn) for k, fn in KINDS.items()] + [(BUTTON, b_button)]
    for path, fn in jobs:
        p = ai.Pic()
        fn(p)
        p.render().save(path)
        print("wrote %s" % os.path.relpath(path, ROOT))
    return 0


if __name__ == "__main__":
    sys.exit(main())
