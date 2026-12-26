#!/usr/bin/env python3
"""Draw the action bar's icons (ROADMAP 0.9.0 T2) into game/art/ui/actions/<name>.png.

Original art, drawn here from simple shapes (no icon pack, no third-party picture), in the
line style of DESIGN_NOTES 9.3 "Icons": drawn large, a dark outline round every shape and
one fill colour from the palette, readable as a silhouette at 24 px. The action bar
(scripts/ui/hud/action_bar.gd) finds each icon by file name and draws a plain stand-in when
one is missing; the owner may replace any file with their own.

    python3 -I scripts/make-action-icons.py            # (re)draw every icon
    python3 -I scripts/make-action-icons.py --check    # exit 1 if one is missing

Then import: .tools/godot --headless --path game --import
Needs Pillow (python3 -m pip install pillow).
"""
import math
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEST = os.path.join(ROOT, "game", "art", "ui", "actions")

BIG = 256          # drawn at this size, then scaled down (smooth edges)
OUT = 64           # the file's size
EDGE = 11          # the outline's width at BIG (about 2.75 px at 64)
INK = (20, 14, 12, 255)

# fills, from the game's palette (scripts/ui/palette.gd, ui_theme.gd)
PARCH = (240, 228, 200, 255)   # parchment: the default fill
CANDLE = (240, 192, 112, 255)
EMBER = (217, 116, 58, 255)
RED = (213, 94, 0, 255)        # vermilion
BLOOD = (181, 68, 58, 255)
GREEN = (63, 199, 154, 255)    # heal
SKY = (86, 180, 233, 255)
BLUE = (79, 143, 224, 255)     # arcane
GOLD = (216, 166, 38, 255)     # divine
PURPLE = (204, 121, 167, 255)
STEEL = (196, 200, 210, 255)
WOOD = (150, 104, 62, 255)
ICE = (190, 232, 250, 255)
ACID = (160, 220, 70, 255)
DARK = (110, 90, 120, 255)


class Pic:
    """Layers of filled shapes; each layer gets its own dark outline (a dilated mask)."""

    def __init__(self):
        from PIL import Image, ImageDraw
        self.Image, self.ImageDraw = Image, ImageDraw
        self.layers = []   # (mask, fill)

    def layer(self, fill):
        m = self.Image.new("L", (BIG, BIG), 0)
        self.layers.append((m, fill))
        return self.ImageDraw.Draw(m)

    def render(self):
        from PIL import ImageFilter
        img = self.Image.new("RGBA", (BIG, BIG), (0, 0, 0, 0))
        for mask, fill in self.layers:
            outline = mask.filter(ImageFilter.MaxFilter(EDGE * 2 + 1))
            img.paste(self.Image.new("RGBA", (BIG, BIG), INK), (0, 0), outline)
            img.paste(self.Image.new("RGBA", (BIG, BIG), fill), (0, 0), mask)
        return img.resize((OUT, OUT), self.Image.LANCZOS)


def P(x, y):
    """A point on a 64-grid, at BIG."""
    k = BIG / 64.0
    return (x * k, y * k)


def poly(d, pts):
    d.polygon([P(*p) for p in pts], fill=255)


def circle(d, cx, cy, r):
    a, b = P(cx - r, cy - r), P(cx + r, cy + r)
    d.ellipse([a, b], fill=255)


def ring(d, cx, cy, r, w):
    a, b = P(cx - r, cy - r), P(cx + r, cy + r)
    d.ellipse([a, b], outline=255, width=int(w * BIG / 64))


def line(d, pts, w):
    d.line([P(*p) for p in pts], fill=255, width=int(w * BIG / 64), joint="curve")
    for p in (pts[0], pts[-1]):   # round ends
        circle(d, p[0], p[1], w / 2.0)


def arc(d, cx, cy, r, a0, a1, w):
    a, b = P(cx - r, cy - r), P(cx + r, cy + r)
    d.arc([a, b], start=a0, end=a1, fill=255, width=int(w * BIG / 64))


def star(d, cx, cy, r_out, r_in, n=5, rot=-90):
    pts = []
    for k in range(n * 2):
        r = r_out if k % 2 == 0 else r_in
        a = math.radians(rot + k * 180.0 / n)
        pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    poly(d, pts)


def arrow(d, a, b, w=6, head=11):
    ang = math.atan2(b[1] - a[1], b[0] - a[0])
    back = (b[0] - math.cos(ang) * head, b[1] - math.sin(ang) * head)
    line(d, [a, back], w)
    l = (back[0] + math.cos(ang + math.pi / 2) * head * 0.8, back[1] + math.sin(ang + math.pi / 2) * head * 0.8)
    r = (back[0] + math.cos(ang - math.pi / 2) * head * 0.8, back[1] + math.sin(ang - math.pi / 2) * head * 0.8)
    poly(d, [b, l, r])


def flame(d, cx, cy, s=1.0):
    """A flame: a round foot and a tip that leans a little, centred on (cx, cy)."""
    r = 12 * s
    pts = []
    for k in range(13):   # the round foot, right to left through the bottom
        a = math.radians(k * 15)
        pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    def bez(p0, p1, p2, n=12):
        return [((1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t * t * p2[0],
                 (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t * t * p2[1]) for t in [i / n for i in range(n + 1)]]
    tip = (cx + r * 0.2, cy - r * 2.4)
    pts += bez((cx - r, cy), (cx - r * 1.1, cy - r * 1.4), tip)[1:]
    pts += bez(tip, (cx + r * 0.6, cy - r * 1.2), (cx + r, cy))[1:]
    poly(d, pts)


# --- the icons --------------------------------------------------------------------------

def i_fire(p):
    """Shoot: a bow and a nocked arrow."""
    d = p.layer(WOOD)
    arc(d, 28, 32, 22, 270, 90, 7)
    d = p.layer(PARCH)
    line(d, [(28, 10), (28, 54)], 2.5)
    d = p.layer(STEEL)
    arrow(d, (12, 32), (58, 32), w=4.5, head=12)


def i_cast(p):
    """Cast a cantrip at a foe: a spark flying."""
    d = p.layer(SKY)
    line(d, [(8, 52), (30, 34)], 5)
    d = p.layer(ICE)
    star(d, 40, 24, 18, 7, n=4, rot=-90)


def i_spell_menu(p):
    """The spell wheel: a ring of four points."""
    d = p.layer(BLUE)
    ring(d, 32, 32, 20, 6)
    d = p.layer(ICE)
    for k in range(4):
        a = math.radians(-90 + k * 90)
        circle(d, 32 + math.cos(a) * 20, 32 + math.sin(a) * 20, 6)
    circle(d, 32, 32, 5)


def i_use_item(p):
    """A potion: a round flask with a cork."""
    d = p.layer(BLOOD)
    circle(d, 32, 40, 17)
    poly(d, [(26, 16), (38, 16), (38, 28), (26, 28)])
    d = p.layer(WOOD)
    poly(d, [(24, 8), (40, 8), (40, 16), (24, 16)])
    d = p.layer(PARCH)
    circle(d, 25, 36, 4)


def i_use_gear(p):
    """Use an item or throw it (0.11.0): a flask in flight on an arc."""
    d = p.layer(PARCH)
    arc(d, 30, 44, 22, 200, 320, 4)
    d = p.layer(EMBER)
    circle(d, 44, 22, 11)
    poly(d, [(40, 6), (48, 6), (48, 13), (40, 13)])
    d = p.layer(WOOD)
    poly(d, [(39, 2), (49, 2), (49, 7), (39, 7)])
    d = p.layer(CANDLE)
    circle(d, 14, 48, 6)


def i_second_wind(p):
    """Second Wind: a heart with a gust."""
    d = p.layer(BLOOD)
    circle(d, 23, 26, 11)
    circle(d, 41, 26, 11)
    poly(d, [(12.5, 30), (51.5, 30), (32, 54)])
    d = p.layer(PARCH)
    arc(d, 30, 30, 10, 200, 340, 4)
    line(d, [(6, 44), (22, 44)], 4)


def i_steady_aim(p):
    """Steady Aim: a crosshair."""
    d = p.layer(PARCH)
    ring(d, 32, 32, 20, 5)
    for a, b in [((32, 4), (32, 18)), ((32, 46), (32, 60)), ((4, 32), (18, 32)), ((46, 32), (60, 32))]:
        line(d, [a, b], 5)
    d = p.layer(RED)
    circle(d, 32, 32, 5)


def i_divine_spark(p):
    """Divine Spark: a sun."""
    d = p.layer(GOLD)
    star(d, 32, 32, 27, 13, n=8, rot=-90)
    d = p.layer(PARCH)
    circle(d, 32, 32, 9)


def i_action_surge(p):
    """Action Surge: a lightning bolt."""
    d = p.layer(CANDLE)
    poly(d, [(36, 4), (14, 36), (30, 36), (24, 60), (50, 24), (34, 24), (42, 4)])


def i_dash(p):
    """Dash: three speed chevrons."""
    d = p.layer(PARCH)
    for x0 in (8, 24, 40):
        line(d, [(x0, 16), (x0 + 14, 32), (x0, 48)], 6)


def i_turn_undead(p):
    """Turn Undead: a raised holy symbol, a ring on a staff."""
    d = p.layer(WOOD)
    line(d, [(32, 30), (32, 60)], 6)
    d = p.layer(GOLD)
    ring(d, 32, 20, 13, 6)
    star(d, 32, 20, 7, 3, n=4)


def i_preserve_life(p):
    """Preserve Life: a heart with a cross."""
    d = p.layer(GREEN)
    circle(d, 23, 26, 11)
    circle(d, 41, 26, 11)
    poly(d, [(12.5, 30), (51.5, 30), (32, 54)])
    d = p.layer(PARCH)
    poly(d, [(29, 18), (35, 18), (35, 26), (43, 26), (43, 32), (35, 32), (35, 40), (29, 40), (29, 32), (21, 32), (21, 26), (29, 26)])


def i_disengage(p):
    """Disengage: a step away, curving back from a blade."""
    d = p.layer(STEEL)
    line(d, [(46, 8), (58, 20)], 5)
    d = p.layer(PARCH)
    arc(d, 40, 40, 22, 180, 290, 6)
    arrow(d, (20, 42), (8, 58), w=6, head=12)


def i_help_action(p):
    """Help: two hands clasped (two arcs meeting) and a star of Advantage."""
    d = p.layer(PARCH)
    poly(d, [(6, 40), (24, 30), (40, 34), (58, 26), (58, 38), (40, 46), (24, 44), (6, 52)])
    d = p.layer(CANDLE)
    star(d, 32, 16, 12, 5)


def i_shove(p):
    """Shove: a palm pushing, a foe tipping over."""
    d = p.layer(PARCH)
    poly(d, [(6, 24), (26, 24), (26, 44), (6, 44)])
    for k, y in enumerate((24, 30, 36)):
        line(d, [(26, y + 2), (32, y + 2)], 5)
    d = p.layer(RED)
    poly(d, [(40, 12), (52, 12), (60, 52), (48, 54)])
    arrow(d, (34, 34), (44, 34), w=4, head=7)


def i_search(p):
    """Search: a magnifying glass."""
    d = p.layer(WOOD)
    line(d, [(38, 38), (56, 56)], 8)
    d = p.layer(ICE)
    circle(d, 26, 26, 15)
    d = p.layer(STEEL)
    ring(d, 26, 26, 17, 5)


def i_descend(p):
    """Take the stairs down: steps and an arrow."""
    d = p.layer(PARCH)
    poly(d, [(6, 56), (6, 46), (20, 46), (20, 36), (34, 36), (34, 26), (48, 26), (48, 16), (58, 16), (58, 56)])
    d = p.layer(CANDLE)
    arrow(d, (16, 8), (16, 32), w=5, head=9)


def i_rest(p):
    """Short rest: a campfire under a moon."""
    d = p.layer(WOOD)
    line(d, [(12, 54), (52, 46)], 6)
    line(d, [(12, 46), (52, 54)], 6)
    d = p.layer(EMBER)
    flame(d, 32, 40, 0.85)
    d = p.layer(CANDLE)
    circle(d, 50, 13, 8)


def i_inspiration(p):
    """Heroic Inspiration: a candle's flame on a candle."""
    d = p.layer(PARCH)
    poly(d, [(23, 36), (41, 36), (41, 60), (23, 60)])
    d = p.layer(CANDLE)
    flame(d, 32, 24, 0.72)


def i_examine(p):
    """Look closer: an open eye."""
    d = p.layer(PARCH)
    d.chord([P(4, 14), P(60, 58)], start=180, end=360, fill=255)
    d.chord([P(4, 6), P(60, 50)], start=0, end=180, fill=255)
    d = p.layer(SKY)
    circle(d, 32, 32, 10)


def i_sheet(p):
    """The character sheet: a scroll."""
    d = p.layer(PARCH)
    poly(d, [(14, 10), (50, 10), (50, 54), (14, 54)])
    d = p.layer(WOOD)
    poly(d, [(10, 6), (54, 6), (54, 14), (10, 14)])
    poly(d, [(10, 50), (54, 50), (54, 58), (10, 58)])
    d = p.layer(DARK)
    for y in (24, 32, 40):
        line(d, [(20, y), (44, y)], 3)


def i_inventory(p):
    """The pack (0.11.0 T3): a satchel with its flap and a brass buckle."""
    d = p.layer(WOOD)
    poly(d, [(12, 24), (52, 24), (54, 56), (10, 56)])
    arc(d, 32, 24, 14, 180, 360, 5)
    d = p.layer(PARCH)
    poly(d, [(12, 24), (52, 24), (48, 40), (16, 40)])
    d = p.layer(CANDLE)
    poly(d, [(28, 36), (36, 36), (36, 46), (28, 46)])


def i_trade(p):
    """Trade with the peddler (0.11.0 T3): a stack of gold coins and one on its edge."""
    d = p.layer(GOLD)
    for y in (48, 40, 32):
        d.ellipse([P(8, y - 7), P(40, y + 7)], fill=255)
    d = p.layer(CANDLE)
    d.ellipse([P(8, 18), P(40, 32)], fill=255)
    d = p.layer(GOLD)
    d.ellipse([P(40, 14), P(58, 50)], fill=255)
    d = p.layer(CANDLE)
    d.ellipse([P(44, 20), P(54, 44)], fill=255)


def i_switch_hero(p):
    """Switch hero: two arrows chasing round."""
    d = p.layer(PARCH)
    arc(d, 32, 32, 20, 200, 340, 6)
    arrow(d, (46, 20), (52, 34), w=6, head=10)
    d = p.layer(CANDLE)
    arc(d, 32, 32, 20, 20, 160, 6)
    arrow(d, (18, 44), (12, 30), w=6, head=10)


def i_talk(p):
    """Talk to the GM: a speech bubble."""
    d = p.layer(PARCH)
    d.ellipse([P(6, 8), P(58, 46)], fill=255)
    poly(d, [(16, 38), (28, 42), (10, 58)])
    d = p.layer(DARK)
    for x in (20, 32, 44):
        circle(d, x, 27, 3.5)


def i_parley(p):
    """Talk a creature round (0.10.0 Influence): two speech bubbles, one answering the other."""
    d = p.layer(PARCH)
    d.ellipse([P(4, 6), P(40, 34)], fill=255)
    poly(d, [(12, 28), (22, 32), (8, 44)])
    d = p.layer(GREEN)
    d.ellipse([P(24, 26), P(60, 54)], fill=255)
    poly(d, [(52, 48), (42, 52), (56, 62)])


def i_end_turn(p):
    """End turn: an hourglass."""
    d = p.layer(WOOD)
    poly(d, [(12, 4), (52, 4), (52, 11), (12, 11)])
    poly(d, [(12, 53), (52, 53), (52, 60), (12, 60)])
    d = p.layer(PARCH)
    poly(d, [(16, 11), (48, 11), (34, 32), (48, 53), (16, 53), (30, 32)])
    d = p.layer(CANDLE)
    poly(d, [(22, 53), (42, 53), (32, 42)])


def i_escape(p):
    """Escape a grapple: a broken chain link."""
    d = p.layer(STEEL)
    arc(d, 22, 32, 14, 30, 330, 7)
    arc(d, 42, 32, 14, 210, 150, 7)


# spells: one picture per kind of spell (damage type, heal, ward, control)
def _bolt(p, fill, core):
    d = p.layer(fill)
    line(d, [(8, 56), (32, 32)], 7)
    d = p.layer(core)
    circle(d, 40, 24, 15)


def i_spell_fire(p):
    d = p.layer(EMBER)
    flame(d, 32, 44, 1.25)
    d = p.layer(CANDLE)
    flame(d, 32, 50, 0.6)


def i_spell_cold(p):
    d = p.layer(ICE)
    for k in range(3):
        a = math.radians(k * 60)
        line(d, [(32 + math.cos(a) * 24, 32 + math.sin(a) * 24), (32 - math.cos(a) * 24, 32 - math.sin(a) * 24)], 6)
    circle(d, 32, 32, 6)


def i_spell_lightning(p):
    d = p.layer(SKY)
    poly(d, [(36, 4), (14, 36), (30, 36), (24, 60), (50, 24), (34, 24), (42, 4)])


def i_spell_thunder(p):
    d = p.layer(PURPLE)
    for r in (8, 17, 26):
        arc(d, 18, 32, r, 300, 60, 5)


def i_spell_acid(p):
    d = p.layer(ACID)
    poly(d, [(32, 6), (46, 30), (32, 58), (18, 30)])
    circle(d, 32, 40, 14)


def i_spell_poison(p):
    d = p.layer(ACID)
    circle(d, 32, 28, 18)
    poly(d, [(22, 40), (42, 40), (40, 54), (24, 54)])
    d = p.layer(INK[:3] + (255,))
    circle(d, 25, 28, 4)
    circle(d, 39, 28, 4)


def i_spell_necrotic(p):
    d = p.layer(DARK)
    circle(d, 32, 28, 18)
    poly(d, [(22, 40), (42, 40), (40, 54), (24, 54)])
    d = p.layer(PARCH)
    circle(d, 25, 28, 4)
    circle(d, 39, 28, 4)


def i_spell_radiant(p):
    d = p.layer(GOLD)
    star(d, 32, 32, 28, 10, n=6)
    d = p.layer(PARCH)
    circle(d, 32, 32, 7)


def i_spell_force(p):
    d = p.layer(BLUE)
    for y in (16, 32, 48):
        arrow(d, (8, y), (54, y), w=4, head=9)


def i_spell_psychic(p):
    d = p.layer(PURPLE)
    circle(d, 32, 32, 22)
    d = p.layer(PARCH)
    arc(d, 32, 32, 12, 0, 300, 5)


def i_spell_heal(p):
    d = p.layer(GREEN)
    poly(d, [(26, 8), (38, 8), (38, 26), (56, 26), (56, 38), (38, 38), (38, 56), (26, 56), (26, 38), (8, 38), (8, 26), (26, 26)])


def i_spell_ward(p):
    d = p.layer(BLUE)
    poly(d, [(32, 4), (56, 14), (52, 40), (32, 60), (12, 40), (8, 14)])
    d = p.layer(PARCH)
    star(d, 32, 30, 11, 5)


def i_spell_control(p):
    d = p.layer(PURPLE)
    for k in range(3):
        ring(d, 32, 32, 8 + k * 9, 4)
    d = p.layer(PARCH)
    circle(d, 32, 32, 4)


def i_spell_utility(p):
    d = p.layer(SKY)
    star(d, 32, 32, 26, 10, n=4)
    d = p.layer(PARCH)
    star(d, 32, 32, 10, 4, n=4, rot=-45)


# the story page's row marks (scripts/view/narration_log.gd): a roll, a blow, a door, a note
def i_row_roll(p):
    """A d20: a hexagon with its face."""
    d = p.layer(PARCH)
    poly(d, [(32, 4), (56, 18), (56, 46), (32, 60), (8, 46), (8, 18)])
    d = p.layer(DARK)
    line(d, [(32, 14), (48, 42), (16, 42), (32, 14)], 4)


def i_row_combat(p):
    """Crossed swords."""
    d = p.layer(STEEL)
    line(d, [(10, 10), (50, 50)], 6)
    line(d, [(54, 10), (14, 50)], 6)
    d = p.layer(WOOD)
    line(d, [(42, 54), (54, 42)], 5)
    line(d, [(10, 42), (22, 54)], 5)


def i_row_door(p):
    """A door in its arch."""
    d = p.layer(WOOD)
    d.chord([P(12, 4), P(52, 44)], start=180, end=360, fill=255)
    poly(d, [(12, 24), (52, 24), (52, 60), (12, 60)])
    d = p.layer(CANDLE)
    circle(d, 44, 40, 4)


def i_row_note(p):
    """A plain note: a small diamond."""
    d = p.layer(EMBER)
    poly(d, [(32, 14), (50, 32), (32, 50), (14, 32)])


ICONS = {name[2:]: fn for name, fn in sorted(globals().items()) if name.startswith("i_") and callable(fn)}


def main():
    os.makedirs(DEST, exist_ok=True)
    if "--check" in sys.argv:
        missing = [n for n in ICONS if not os.path.exists(os.path.join(DEST, n + ".png"))]
        print("missing: %s" % ", ".join(missing) if missing else "all %d action icons present" % len(ICONS))
        return 1 if missing else 0
    for n, fn in ICONS.items():
        p = Pic()
        fn(p)
        path = os.path.join(DEST, n + ".png")
        p.render().save(path)
        print("wrote %s" % os.path.relpath(path, ROOT))
    return 0


if __name__ == "__main__":
    sys.exit(main())
