#!/usr/bin/env python3
"""Draw the item icons (ROADMAP 0.11.0 T5, "Seen and heard") into game/art/items/.

Original 32x32 pixel-art stand-ins, drawn here from simple shapes in the line style of the
0.9.0 action icons (scripts/make-action-icons.py, DESIGN_NOTES 9.3 "Icons"): each shape one
fill from the game's palette with a dark outline round it, drawn large and scaled down, then
the edge made crisp (a hard alpha edge, so it reads as pixel art at 1x and 2x). No icon pack
and no third-party picture: game-icons.net could not be reached from the machine that made
0.11.0, and the owner will draw the real ones.

What it writes (ItemIcons.texture(key) looks them up in this order, scripts/view/item_icons.gd):
  game/art/items/<key>.png             one item's own icon (potion_of_healing, longsword, gp ...)
  game/art/items/_family_<name>.png    a shape shared by many keys (sword, axe, bow, cloak ...),
                                       picked by words in the key (ItemIcons.FAMILIES)
  game/art/items/_category_<cat>.png   one per catalogue category (weapon, armor, potion, ...)
  game/art/items/_generic.png          anything else

    python3 -I scripts/make-item-icons.py            # (re)draw every icon (overwrites only its own)
    python3 -I scripts/make-item-icons.py --check    # exit 1 if one is missing
    python3 -I scripts/make-item-icons.py --list     # the names it draws

It never overwrites a file it didn't draw: an icon whose bytes differ from the last drawing
recorded in game/art/items/ICONS.json counts as the owner's and is kept.
Then import: .tools/godot --headless --path game --import
Needs Pillow (python3 -m pip install pillow).
"""
import hashlib
import json
import math
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEST = os.path.join(ROOT, "game", "art", "items")
RECORD = os.path.join(DEST, "ICONS.json")

GRID = 32          # coordinates are on a 32 grid
BIG = 256          # drawn at this size (8x), then scaled down
OUT = 32           # the file's size
EDGE = 8           # the outline's width at BIG: one pixel at 32
INK = (24, 16, 14, 255)

# fills, from the game's palette (scripts/ui/palette.gd, the action icons)
PARCH = (240, 228, 200, 255)
CANDLE = (240, 192, 112, 255)
EMBER = (217, 116, 58, 255)
BLOOD = (181, 68, 58, 255)
RED = (213, 64, 52, 255)
GREEN = (63, 199, 154, 255)
SKY = (86, 180, 233, 255)
BLUE = (79, 143, 224, 255)
GOLD = (216, 166, 38, 255)
PURPLE = (204, 121, 167, 255)
VIOLET = (150, 110, 210, 255)
STEEL = (196, 200, 210, 255)
IRON = (130, 136, 150, 255)
WOOD = (150, 104, 62, 255)
LEATHER = (166, 112, 70, 255)
DARKWOOD = (104, 70, 44, 255)
CLOTH = (190, 170, 130, 255)
ICE = (190, 232, 250, 255)
ACID = (160, 220, 70, 255)
COPPER = (196, 112, 64, 255)
SILVER = (214, 220, 228, 255)
ELECTRUM = (222, 206, 140, 255)
PLATINUM = (226, 236, 244, 255)
DARK = (110, 90, 120, 255)
WHITE = (250, 246, 236, 255)


class Pic:
    """Layers of filled shapes; each layer gets its own dark outline (a dilated mask)."""

    def __init__(self):
        from PIL import Image, ImageDraw
        self.Image, self.ImageDraw = Image, ImageDraw
        self.layers = []   # (mask, fill, outlined)

    def layer(self, fill, outlined=True):
        m = self.Image.new("L", (BIG, BIG), 0)
        self.layers.append((m, fill, outlined))
        return self.ImageDraw.Draw(m)

    def render(self):
        from PIL import ImageFilter
        img = self.Image.new("RGBA", (BIG, BIG), (0, 0, 0, 0))
        for mask, fill, outlined in self.layers:
            if outlined:
                outline = mask.filter(ImageFilter.MaxFilter(EDGE * 2 + 1))
                img.paste(self.Image.new("RGBA", (BIG, BIG), INK), (0, 0), outline)
            img.paste(self.Image.new("RGBA", (BIG, BIG), fill), (0, 0), mask)
        small = img.resize((OUT, OUT), self.Image.BOX)
        # crisp pixel edges: alpha is all or nothing
        px = small.load()
        for y in range(OUT):
            for x in range(OUT):
                r, g, b, a = px[x, y]
                px[x, y] = (r, g, b, 255) if a >= 110 else (0, 0, 0, 0)
        return small


def P(x, y):
    k = BIG / float(GRID)
    return (x * k, y * k)


def W(w):
    return max(1, int(w * BIG / GRID))


def poly(d, pts):
    d.polygon([P(*p) for p in pts], fill=255)


def rect(d, x0, y0, x1, y1):
    d.rectangle([P(x0, y0), P(x1, y1)], fill=255)


def circle(d, cx, cy, r):
    d.ellipse([P(cx - r, cy - r), P(cx + r, cy + r)], fill=255)


def ellipse(d, cx, cy, rx, ry):
    d.ellipse([P(cx - rx, cy - ry), P(cx + rx, cy + ry)], fill=255)


def ring(d, cx, cy, r, w):
    d.ellipse([P(cx - r, cy - r), P(cx + r, cy + r)], outline=255, width=W(w))


def line(d, pts, w):
    d.line([P(*p) for p in pts], fill=255, width=W(w), joint="curve")
    for p in (pts[0], pts[-1]):
        circle(d, p[0], p[1], w / 2.0)


def arc(d, cx, cy, r, a0, a1, w):
    d.arc([P(cx - r, cy - r), P(cx + r, cy + r)], start=a0, end=a1, fill=255, width=W(w))


def star(d, cx, cy, r_out, r_in, n=5, rot=-90):
    pts = []
    for k in range(n * 2):
        r = r_out if k % 2 == 0 else r_in
        a = math.radians(rot + k * 180.0 / n)
        pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    poly(d, pts)


def rot(pts, cx, cy, deg):
    a = math.radians(deg)
    c, s = math.cos(a), math.sin(a)
    return [(cx + (x - cx) * c - (y - cy) * s, cy + (x - cx) * s + (y - cy) * c) for x, y in pts]


def shine(p, pts):
    """A small un-outlined highlight (pixel art's top-left light)."""
    d = p.layer(WHITE, outlined=False)
    poly(d, pts)


# --- shapes reused by many icons -----------------------------------------------------------

def potion(p, liquid, size=1.0, neck=WOOD, glow=False):
    """A round flask with a cork; bigger and brighter for stronger potions."""
    r = 8.5 * size
    cy = 20.5
    d = p.layer(STEEL)
    rect(d, 13.5, cy - r - 5, 18.5, cy - r + 2)
    circle(d, 16, cy, r)
    d = p.layer(liquid, outlined=False)
    d.chord([P(16 - r + 1.2, cy - r + 1.2), P(16 + r - 1.2, cy + r - 1.2)], start=-10, end=190, fill=255)
    d = p.layer(neck)
    rect(d, 13, cy - r - 8, 19, cy - r - 4)
    shine(p, [(16 - r * 0.6, cy - r * 0.2), (16 - r * 0.3, cy - r * 0.6), (16 - r * 0.15, cy - r * 0.45), (16 - r * 0.45, cy - r * 0.05)])
    if glow:
        d = p.layer(WHITE, outlined=False)
        star(d, 25.5, 7, 3.2, 1.1, n=4)


def sword(p, blade=STEEL, length=1.0, hilt=GOLD, grip=LEATHER, deg=45, wide=1.0, gem=None):
    """A sword, point up-right (deg 45 = diagonal)."""
    L = 22 * length
    cx, cy = 16, 16
    bw = 2.2 * wide
    blade_pts = [(cx - bw, cy + 4), (cx - bw, cy + 4 - L), (cx, cy + 4 - L - 3 * wide), (cx + bw, cy + 4 - L), (cx + bw, cy + 4)]
    top = 13 - L / 2.0
    shift = (16 - (cy + 4 - L / 2.0 + 4))   # centre the whole thing
    def sh(pts):
        return rot([(x, y + shift) for x, y in pts], 16, 16, deg)
    d = p.layer(blade)
    poly(d, sh(blade_pts))
    d = p.layer(hilt)
    poly(d, sh([(cx - 6, cy + 4), (cx + 6, cy + 4), (cx + 6, cy + 6.5), (cx - 6, cy + 6.5)]))
    d = p.layer(grip)
    poly(d, sh([(cx - 1.6, cy + 6.5), (cx + 1.6, cy + 6.5), (cx + 1.6, cy + 12), (cx - 1.6, cy + 12)]))
    d = p.layer(hilt)
    c = sh([(cx, cy + 13.3)])[0]
    circle(d, c[0], c[1], 2.2)
    if gem:
        d = p.layer(gem, outlined=False)
        c = sh([(cx, cy + 5.25)])[0]
        circle(d, c[0], c[1], 1.2)
    _ = top


def axe(p, head=STEEL, haft=WOOD, double=False, size=1.0):
    d = p.layer(haft)
    line(d, [(9, 28), (23, 6)], 3)
    d = p.layer(head)
    s = size
    blade = [(19, 8), (19 + 9 * s, 4 - 2 * s), (19 + 10 * s, 12), (19 + 7 * s, 17 + 2 * s), (19, 13)]
    poly(d, rot(blade, 21, 10, 32))
    if double:
        b2 = [(x - 2 * (x - 19), y) for x, y in blade]
        poly(d, rot(b2, 21, 10, 32))


def bow(p, string=PARCH, wood=WOOD, long=False, arrow=True):
    r = 13 if long else 11
    d = p.layer(wood)
    arc(d, 9, 16, r, 270, 90, 3)
    d = p.layer(string, outlined=False)
    line(d, [(9, 16 - r), (9, 16 + r)], 0.8)
    if arrow:
        d = p.layer(STEEL)
        line(d, [(6, 16), (26, 16)], 1.6)
        poly(d, [(29, 16), (24.5, 13), (24.5, 19)])
        d = p.layer(EMBER)
        poly(d, [(5, 16), (8, 13), (10, 13), (8, 16), (10, 19), (8, 19)])


def crossbow(p, heavy=False):
    d = p.layer(DARKWOOD)
    line(d, [(16, 6), (16, 28)], 4 if heavy else 3)
    d = p.layer(IRON)
    arc(d, 16, 16, 11 if heavy else 9, 200, 340, 3)
    d = p.layer(PARCH, outlined=False)
    line(d, [(6, 13), (16, 18), (26, 13)], 0.8)
    d = p.layer(STEEL)
    poly(d, [(16, 2.5), (13.5, 7), (18.5, 7)])


def armor_shirt(p, fill, sleeves=True, plates=False, studs=False, rings=False, scales=False):
    d = p.layer(fill)
    body = [(9, 7), (13, 5), (16, 7), (19, 5), (23, 7), (24, 27), (8, 27)]
    poly(d, body)
    if sleeves:
        poly(d, [(9, 7), (4, 12), (6, 17), (9.5, 14)])
        poly(d, [(23, 7), (28, 12), (26, 17), (22.5, 14)])
    if plates:
        d = p.layer(STEEL)
        poly(d, [(10, 9), (22, 9), (21, 18), (16, 21), (11, 18)])
        shine(p, [(12, 10), (15, 10), (13, 15), (12, 14)])
    if studs:
        d = p.layer(GOLD, outlined=False)
        for x in (12, 16, 20):
            for y in (11, 16, 21):
                circle(d, x, y, 0.9)
    if rings:
        d = p.layer(INK, outlined=False)
        for y in (11, 15, 19, 23):
            for x in range(11, 22, 3):
                ring(d, x + (1.5 if (y // 4) % 2 else 0), y, 1.2, 0.6)
    if scales:
        d = p.layer(INK, outlined=False)
        for y in (12, 17, 22):
            for x in range(10, 23, 4):
                arc(d, x, y, 2.2, 0, 180, 0.6)


def cloak(p, fill, clasp=GOLD, lining=None):
    d = p.layer(fill)
    poly(d, [(12, 5), (20, 5), (26, 27), (21, 28), (16, 26), (11, 28), (6, 27)])
    if lining:
        d = p.layer(lining, outlined=False)
        poly(d, [(14, 9), (18, 9), (21, 25), (16, 23.5), (11, 25)])
    d = p.layer(clasp)
    circle(d, 16, 6.5, 2.2)


def boots(p, fill, cuff=None, wing=False):
    d = p.layer(fill)
    poly(d, [(8, 6), (14, 6), (14, 21), (20, 22), (21, 27), (7, 27)])
    d = p.layer(fill)
    poly(d, [(15, 4), (21, 4), (21, 18), (27, 19), (28, 24), (19, 24), (15, 22)])
    if cuff:
        d = p.layer(cuff)
        rect(d, 7.5, 5, 14.5, 8)
        rect(d, 14.5, 3, 21.5, 6)
    if wing:
        d = p.layer(WHITE)
        poly(d, [(21, 9), (28, 5), (27, 8), (29, 9), (23, 12)])


def glove(p, fill, cuff=None, knuckles=None):
    d = p.layer(fill)
    rect(d, 9, 13, 21, 26)
    for x in (9.5, 12.5, 15.5, 18.5):
        rect(d, x, 5 + abs(x - 14) * 0.4, x + 2.6, 14)
    poly(d, [(21, 17), (26, 12), (28, 14), (22, 22)])
    if cuff:
        d = p.layer(cuff)
        rect(d, 8, 23, 22, 28)
    if knuckles:
        d = p.layer(knuckles, outlined=False)
        rect(d, 9.5, 12, 21, 14.5)


def scroll(p, paper=PARCH, seal=BLOOD, rune=None):
    d = p.layer(paper)
    rect(d, 8, 7, 24, 25)
    d = p.layer(CLOTH)
    ellipse(d, 8, 16, 2.6, 10)
    ellipse(d, 24, 16, 2.6, 10)
    d = p.layer(INK, outlined=False)
    for y in (11, 14, 17, 20):
        line(d, [(11.5, y), (20.5, y)], 0.7)
    if rune:
        d = p.layer(rune, outlined=False)
        star(d, 16, 15.5, 4, 1.6, n=4)
    d = p.layer(seal)
    circle(d, 16, 25, 2.6)


def ring_icon(p, band=GOLD, gem=None):
    d = p.layer(band)
    ring(d, 16, 19, 8, 3)
    if gem:
        d = p.layer(gem)
        poly(d, [(16, 4), (21, 8.5), (16, 13), (11, 8.5)])
        shine(p, [(14.5, 7), (16, 5.5), (16.5, 6.5), (15, 8)])


def wand(p, wood=DARKWOOD, tip=SKY):
    d = p.layer(wood)
    line(d, [(7, 26), (22, 10)], 2.6)
    d = p.layer(tip)
    star(d, 24, 8, 5.5, 2, n=4, rot=-45)


def rod(p, metal=IRON, head=GOLD):
    d = p.layer(metal)
    line(d, [(8, 26), (21, 11)], 3.2)
    d = p.layer(head)
    circle(d, 23, 9, 4.5)
    d = p.layer(head)
    circle(d, 7.5, 26.5, 2)


def staff(p, wood=WOOD, head=SKY):
    d = p.layer(wood)
    line(d, [(10, 29), (21, 5)], 2.6)
    d = p.layer(head)
    circle(d, 21.5, 5.5, 3.6)
    shine(p, [(20, 4.5), (21.5, 3), (22, 4), (20.8, 5.2)])


def amulet(p, chain=GOLD, gem=BLUE):
    d = p.layer(chain)
    arc(d, 16, 9, 9, 0, 180, 1.4)
    d = p.layer(chain)
    circle(d, 16, 21, 6)
    d = p.layer(gem)
    circle(d, 16, 21, 3.6)
    shine(p, [(14.3, 19.6), (15.6, 18.6), (16, 19.4), (14.8, 20.4)])


def bag(p, fill=LEATHER, tie=GOLD, big=False, mark=None):
    r = 10 if big else 9
    d = p.layer(fill)
    ellipse(d, 16, 19.5, r, r - 1)
    poly(d, [(11, 9), (21, 9), (19, 13), (13, 13)])
    d = p.layer(fill)
    poly(d, [(10, 5), (14, 8.5), (18, 8.5), (22, 5), (21, 10), (11, 10)])
    d = p.layer(tie)
    rect(d, 11.5, 9.5, 20.5, 11.5)
    if mark:
        d = p.layer(mark, outlined=False)
        star(d, 16, 20, 4, 1.6, n=4)


def coins(p, fill, n=3):
    d = p.layer(fill)
    spots = [(12, 22), (20, 22), (16, 15)][:n] if n <= 3 else [(10, 23), (16, 23), (22, 23), (13, 16), (19, 16), (16, 9)][:n]
    for x, y in spots:
        ellipse(d, x, y, 6, 4.6)
    d = p.layer(INK, outlined=False)
    for x, y in spots:
        ring(d, x, y, 2.8, 0.6)


def torch(p):
    d = p.layer(WOOD)
    line(d, [(12, 28), (18, 12)], 3)
    d = p.layer(CLOTH)
    poly(d, rot([(15, 9), (21, 9), (21, 14), (15, 14)], 18, 11.5, 20))
    d = p.layer(EMBER)
    poly(d, [(14, 9), (17, 1.5), (19, 5), (21, 2.5), (23, 9), (19, 11.5)])
    d = p.layer(CANDLE, outlined=False)
    poly(d, [(17, 8.5), (18.5, 4.5), (20, 6.5), (21, 8.5), (19, 10)])


def lantern(p, glass=CANDLE, hooded=False):
    d = p.layer(IRON)
    ring(d, 16, 5, 3, 1.2)
    rect(d, 10, 7, 22, 10)
    rect(d, 10, 24, 22, 27)
    d = p.layer(glass)
    rect(d, 11.5, 10, 20.5, 24)
    d = p.layer(IRON, outlined=False)
    rect(d, 15.3, 10, 16.7, 24)
    if hooded:
        d = p.layer(IRON)
        poly(d, [(9, 7), (23, 7), (21, 3), (11, 3)])
    shine(p, [(12.5, 11.5), (14, 11.5), (14, 16), (12.5, 16)])


def flask(p, liquid, label=None, square=False):
    d = p.layer(PARCH if not square else STEEL)
    rect(d, 13.5, 4, 18.5, 11)
    if square:
        rect(d, 9, 10, 23, 27)
    else:
        circle(d, 16, 19.5, 8)
    d = p.layer(liquid, outlined=False)
    if square:
        rect(d, 10.2, 14, 21.8, 25.8)
    else:
        d.chord([P(9.2, 12.7), P(22.8, 26.3)], start=-20, end=200, fill=255)
    d = p.layer(DARKWOOD)
    rect(d, 13, 2.5, 19, 5.5)
    if label:
        d = p.layer(label, outlined=False)
        rect(d, 12.5, 17, 19.5, 21)


def rope(p):
    d = p.layer(CLOTH)
    ring(d, 16, 17, 10, 3)
    ring(d, 16, 17, 5.5, 3)
    d = p.layer(CLOTH)
    line(d, [(24, 22), (28, 29)], 2.6)


def chain(p):
    d = p.layer(IRON)
    for k in range(4):
        cx, cy = 7 + k * 6, 8 + k * 6
        ellipse(d, cx, cy, 4, 2.6) if k % 2 == 0 else ellipse(d, cx, cy, 2.6, 4)
    d = p.layer(INK, outlined=False)
    for k in range(4):
        cx, cy = 7 + k * 6, 8 + k * 6
        ellipse(d, cx, cy, 2, 1) if k % 2 == 0 else ellipse(d, cx, cy, 1, 2)


def kit(p, fill, mark, mark_fill):
    """A box with a mark: kits and tools."""
    d = p.layer(fill)
    rect(d, 5, 10, 27, 26)
    d = p.layer(DARKWOOD)
    rect(d, 12, 6, 20, 10)
    d = p.layer(mark_fill, outlined=False)
    mark(d)


def shield(p, face=WOOD, boss=STEEL, rim=IRON, emblem=None):
    d = p.layer(rim)
    poly(d, [(5, 5), (27, 5), (27, 15), (16, 29), (5, 15)])
    d = p.layer(face, outlined=False)
    poly(d, [(7.2, 7.2), (24.8, 7.2), (24.8, 14.5), (16, 26), (7.2, 14.5)])
    d = p.layer(boss)
    circle(d, 16, 14, 3.2)
    if emblem:
        d = p.layer(emblem, outlined=False)
        star(d, 16, 14, 2.4, 1, n=4)


# --- the icons ----------------------------------------------------------------------------
# I[name] = drawing function. Names are file names: an item key, _family_<f>, _category_<c>,
# _generic.

I = {}


def icon(name):
    def wrap(fn):
        I[name] = fn
        return fn
    return wrap


# potions by strength: the SRD's four Potions of Healing, red deepening with size and shine
I["potion_of_healing"] = lambda p: potion(p, RED, 0.85)
I["potion_of_healing_greater"] = lambda p: potion(p, (230, 60, 110, 255), 0.95, neck=GOLD)
I["potion_of_healing_superior"] = lambda p: potion(p, (200, 40, 150, 255), 1.05, neck=GOLD, glow=True)
I["potion_of_healing_supreme"] = lambda p: potion(p, (150, 60, 220, 255), 1.15, neck=SILVER, glow=True)
I["potion_of_fire_breath"] = lambda p: potion(p, EMBER, 0.95)
I["potion_of_climbing"] = lambda p: potion(p, LEATHER, 0.9)
I["potion_of_water_breathing"] = lambda p: potion(p, SKY, 0.9)
I["potion_of_giant_strength"] = lambda p: potion(p, GOLD, 1.0, glow=True)
I["potion_of_invisibility"] = lambda p: potion(p, ICE, 0.95, glow=True)
I["potion_of_poison"] = lambda p: potion(p, ACID, 0.9, neck=DARK)
I["antitoxin"] = lambda p: flask(p, ACID, label=PARCH)
I["_family_potion"] = lambda p: potion(p, VIOLET, 0.9)
I["_category_potion"] = I["_family_potion"]

# swords and blades
I["longsword"] = lambda p: sword(p)
I["shortsword"] = lambda p: sword(p, length=0.8, wide=1.0)
I["greatsword"] = lambda p: sword(p, length=1.05, wide=1.35, hilt=IRON)
I["scimitar"] = lambda p: sword(p, length=0.9, wide=1.25, hilt=CANDLE)
I["rapier"] = lambda p: sword(p, length=1.05, wide=0.6, hilt=SILVER)
I["dagger"] = lambda p: sword(p, length=0.55, wide=0.9, hilt=IRON)
I["weapon_plus_1"] = lambda p: sword(p, blade=ICE, gem=SKY)
I["weapon_plus_2"] = lambda p: sword(p, blade=ICE, gem=VIOLET, hilt=SILVER)
I["weapon_plus_3"] = lambda p: sword(p, blade=WHITE, gem=PURPLE, hilt=PLATINUM)
I["_family_sword"] = I["longsword"]
I["_family_dagger"] = I["dagger"]

# axes
I["handaxe"] = lambda p: axe(p, size=0.8)
I["battleaxe"] = lambda p: axe(p, size=1.0)
I["greataxe"] = lambda p: axe(p, size=1.05, double=True)
I["_family_axe"] = I["battleaxe"]


@icon("_family_hammer")
def i_hammer(p):
    d = p.layer(WOOD)
    line(d, [(9, 28), (21, 8)], 3)
    d = p.layer(IRON)
    poly(d, rot([(14, 4), (28, 4), (28, 11), (14, 11)], 21, 7.5, 30))


@icon("_family_mace")
def i_mace(p):
    d = p.layer(WOOD)
    line(d, [(9, 28), (19, 11)], 3)
    d = p.layer(IRON)
    star(d, 21, 9, 7, 4, n=6)
    d = p.layer(STEEL)
    circle(d, 21, 9, 3.4)


@icon("_family_spear")
def i_spear(p):
    d = p.layer(WOOD)
    line(d, [(5, 28), (22, 9)], 2.4)
    d = p.layer(STEEL)
    poly(d, rot([(25, 2), (28, 8), (25, 13), (22, 8)], 25, 7.5, 42))


@icon("_family_club")
def i_club(p):
    d = p.layer(WOOD)
    poly(d, [(8, 27), (11, 29), (25, 9), (22, 4), (18, 5)])
    d = p.layer(DARKWOOD, outlined=False)
    circle(d, 20, 10, 1.2)
    circle(d, 16, 16, 1.0)


@icon("_family_staff")
def i_quarterstaff(p):
    d = p.layer(WOOD)
    line(d, [(7, 28), (25, 4)], 2.8)
    d = p.layer(IRON)
    line(d, [(8.5, 26), (10, 24)], 3.2)
    line(d, [(22, 8), (23.5, 6)], 3.2)


@icon("_family_whip")
def i_whip(p):
    d = p.layer(LEATHER)
    line(d, [(6, 27), (10, 22)], 3)
    arc(d, 17, 16, 8, 140, 400, 1.6)


@icon("_family_sling")
def i_sling(p):
    d = p.layer(LEATHER)
    line(d, [(6, 6), (14, 20)], 1.4)
    line(d, [(26, 6), (18, 20)], 1.4)
    ellipse(d, 16, 22, 4.5, 3)
    d = p.layer(STEEL)
    circle(d, 16, 21, 2)


I["shortbow"] = lambda p: bow(p)
I["longbow"] = lambda p: bow(p, long=True)
I["_family_bow"] = I["shortbow"]
I["crossbow_light"] = lambda p: crossbow(p)
I["crossbow_heavy"] = lambda p: crossbow(p, heavy=True)
I["_family_crossbow"] = I["crossbow_light"]


@icon("_category_ammunition")
def i_arrows(p):
    d = p.layer(STEEL)
    for dx in (-4, 0, 4):
        line(d, [(10 + dx, 26), (20 + dx, 6)], 1.4)
        poly(d, rot([(20 + dx, 3), (22.5 + dx, 8), (17.5 + dx, 8)], 20 + dx, 6, 27))
    d = p.layer(EMBER)
    for dx in (-4, 0, 4):
        poly(d, rot([(8 + dx, 24), (12 + dx, 24), (12 + dx, 29), (8 + dx, 29)], 10 + dx, 26, 27))


I["_family_arrows"] = I["_category_ammunition"]


@icon("_family_bolts")
def i_bolts(p):
    d = p.layer(IRON)
    for dx in (-3, 3):
        line(d, [(11 + dx, 26), (19 + dx, 8)], 1.8)
        poly(d, rot([(19 + dx, 4), (22 + dx, 9), (16 + dx, 9)], 19 + dx, 7, 24))


@icon("_family_sling_bullets")
def i_bullets(p):
    d = p.layer(IRON)
    for x, y in [(11, 20), (20, 21), (15, 13)]:
        circle(d, x, y, 4.2)
    shine(p, [(9.5, 18.5), (11, 17.3), (11.6, 18), (10.2, 19.2)])


@icon("_category_weapon")
def i_weapon(p):
    d = p.layer(STEEL)
    line(d, [(6, 6), (24, 24)], 2.6)
    line(d, [(26, 6), (8, 24)], 2.6)
    d = p.layer(WOOD)
    line(d, [(22, 27), (27, 22)], 2.4)
    line(d, [(5, 22), (10, 27)], 2.4)


# armour, by its kind
I["padded_armor"] = lambda p: armor_shirt(p, CLOTH)
I["leather_armor"] = lambda p: armor_shirt(p, LEATHER)
I["studded_leather_armor"] = lambda p: armor_shirt(p, LEATHER, studs=True)
I["hide_armor"] = lambda p: armor_shirt(p, (140, 120, 90, 255), sleeves=False)
I["chain_shirt"] = lambda p: armor_shirt(p, IRON, sleeves=False, rings=True)
I["scale_mail"] = lambda p: armor_shirt(p, IRON, scales=True)
I["breastplate"] = lambda p: armor_shirt(p, LEATHER, sleeves=False, plates=True)
I["half_plate_armor"] = lambda p: armor_shirt(p, IRON, plates=True)
I["ring_mail"] = lambda p: armor_shirt(p, IRON, rings=True)
I["chain_mail"] = lambda p: armor_shirt(p, STEEL, rings=True)
I["splint_armor"] = lambda p: armor_shirt(p, IRON, scales=True, plates=True)
I["plate_armor"] = lambda p: armor_shirt(p, STEEL, plates=True)
I["adamantine_armor"] = lambda p: armor_shirt(p, (120, 150, 170, 255), plates=True)
I["armor_plus_1"] = lambda p: armor_shirt(p, ICE, plates=True)
I["_family_light_armor"] = I["leather_armor"]
I["_family_medium_armor"] = I["chain_shirt"]
I["_family_heavy_armor"] = I["plate_armor"]
I["_category_armor"] = I["chain_mail"]

I["shield"] = lambda p: shield(p)
I["shield_plus_1"] = lambda p: shield(p, face=SKY, emblem=WHITE)
I["_category_shield"] = I["shield"]

# scrolls, rings, wands, rods, staves
I["spell_scroll"] = lambda p: scroll(p, rune=BLUE)
I["_family_scroll"] = I["spell_scroll"]
I["_category_scroll"] = I["spell_scroll"]
I["ring_of_protection"] = lambda p: ring_icon(p, band=SILVER, gem=SKY)
I["_family_ring"] = lambda p: ring_icon(p, gem=BLOOD)
I["_category_ring"] = I["_family_ring"]
I["wand_of_magic_missiles"] = lambda p: wand(p, tip=VIOLET)
I["_family_wand"] = lambda p: wand(p)
I["_category_wand"] = I["_family_wand"]
I["_family_rod"] = lambda p: rod(p)
I["_category_rod"] = I["_family_rod"]
I["_family_magic_staff"] = lambda p: staff(p)
I["_category_staff"] = I["_family_magic_staff"]

# wondrous things worn
I["cloak_of_protection"] = lambda p: cloak(p, BLUE, lining=SKY)
I["cloak_of_elvenkind"] = lambda p: cloak(p, GREEN, lining=(40, 140, 110, 255))
I["_family_cloak"] = lambda p: cloak(p, BLOOD, lining=(140, 50, 44, 255))
I["boots_of_elvenkind"] = lambda p: boots(p, (80, 140, 90, 255), cuff=GREEN)
I["boots_of_striding_and_springing"] = lambda p: boots(p, LEATHER, cuff=GOLD, wing=True)
I["_family_boots"] = lambda p: boots(p, LEATHER, cuff=DARKWOOD)
I["gloves_of_thievery"] = lambda p: glove(p, DARK, cuff=(80, 64, 90, 255))
I["gauntlets_of_ogre_power"] = lambda p: glove(p, IRON, cuff=STEEL, knuckles=GOLD)
I["_family_gloves"] = lambda p: glove(p, LEATHER, cuff=DARKWOOD)
I["brooch_of_shielding"] = lambda p: amulet(p, chain=SILVER, gem=SKY)
I["_family_amulet"] = lambda p: amulet(p)


@icon("_family_bracers")
def i_bracers(p):
    d = p.layer(LEATHER)
    poly(d, [(6, 8), (14, 6), (15, 26), (7, 25)])
    poly(d, [(17, 7), (25, 9), (24, 26), (16, 26)])
    d = p.layer(GOLD, outlined=False)
    rect(d, 7, 12, 14.5, 13.5)
    rect(d, 17, 13, 24.5, 14.5)
    rect(d, 7, 19, 14.5, 20.5)
    rect(d, 17, 20, 24.5, 21.5)


@icon("_family_circlet")
def i_circlet(p):
    d = p.layer(GOLD)
    ellipse(d, 16, 19, 12, 6)
    d = p.layer(GOLD)
    poly(d, [(10, 16), (13, 9), (16, 13), (19, 9), (22, 16)])
    d = p.layer(EMBER)
    poly(d, [(16, 8), (19, 12), (16, 16), (13, 12)])


@icon("_family_headband")
def i_headband(p):
    d = p.layer(BLUE)
    arc(d, 16, 20, 11, 190, 350, 4)
    d = p.layer(GOLD)
    circle(d, 16, 9.5, 3)


@icon("_family_goggles")
def i_goggles(p):
    d = p.layer(LEATHER)
    line(d, [(3, 16), (29, 16)], 2.4)
    d = p.layer(IRON)
    circle(d, 10.5, 16, 5.5)
    circle(d, 21.5, 16, 5.5)
    d = p.layer(GREEN, outlined=False)
    circle(d, 10.5, 16, 3.5)
    circle(d, 21.5, 16, 3.5)


@icon("_family_belt")
def i_belt(p):
    d = p.layer(LEATHER)
    rect(d, 3, 13, 29, 19)
    d = p.layer(GOLD)
    rect(d, 12, 11, 20, 21)
    d = p.layer(LEATHER, outlined=False)
    rect(d, 14, 13.5, 18, 18.5)


@icon("_family_dust")
def i_dust(p):
    bag(p, fill=CLOTH, tie=DARK)
    d = p.layer(PARCH, outlined=False)
    for x, y in [(24, 5), (27, 9), (22, 3), (28, 4)]:
        circle(d, x, y, 1.0)


I["bag_of_holding"] = lambda p: bag(p, fill=DARK, tie=GOLD, big=True, mark=VIOLET)
I["_family_bag"] = lambda p: bag(p)
I["backpack"] = lambda p: bag(p, fill=CLOTH, tie=LEATHER, big=True)
I["pouch"] = lambda p: bag(p, fill=LEATHER, tie=DARKWOOD)
I["_category_pack"] = I["backpack"]


@icon("_category_wondrous")
def i_wondrous(p):
    d = p.layer(VIOLET)
    star(d, 16, 16, 13, 5, n=4)
    d = p.layer(WHITE, outlined=False)
    star(d, 16, 16, 4.5, 1.8, n=4, rot=-45)


# coins by denomination (SRD 5.2.1: cp, sp, ep, gp, pp), piles by worth
I["cp"] = lambda p: coins(p, COPPER, 3)
I["sp"] = lambda p: coins(p, SILVER, 3)
I["ep"] = lambda p: coins(p, ELECTRUM, 3)
I["gp"] = lambda p: coins(p, GOLD, 3)
I["pp"] = lambda p: coins(p, PLATINUM, 3)
I["_family_coin_pile"] = lambda p: coins(p, GOLD, 6)
I["_category_coin"] = I["gp"]

# adventuring gear
I["rope"] = rope
I["_family_rope"] = rope
I["torch"] = torch
I["lantern_hooded"] = lambda p: lantern(p, hooded=True)
I["lantern_bullseye"] = lambda p: lantern(p, glass=(250, 220, 140, 255))
I["_family_lantern"] = lambda p: lantern(p)
I["lamp"] = lambda p: lantern(p, glass=EMBER)
I["oil"] = lambda p: flask(p, (200, 170, 70, 255), label=PARCH)
I["alchemists_fire"] = lambda p: flask(p, EMBER, label=RED)
I["holy_water"] = lambda p: flask(p, ICE, label=GOLD)
I["acid"] = lambda p: flask(p, ACID, label=DARK, square=True)
I["_family_flask"] = lambda p: flask(p, SKY)
I["chain"] = chain
I["_family_chain"] = chain


@icon("caltrops")
def i_caltrops(p):
    d = p.layer(IRON)
    for x, y in [(10, 12), (21, 11), (15, 21), (24, 23)]:
        star(d, x, y, 4.6, 1.4, n=4, rot=-45 + x * 7)


@icon("ball_bearings")
def i_bearings(p):
    d = p.layer(STEEL)
    for x, y in [(9, 21), (16, 23), (23, 21), (12, 15), (20, 15), (16, 9)]:
        circle(d, x, y, 3.2)
    shine(p, [(15, 7.8), (16.2, 7), (16.6, 7.6), (15.6, 8.6)])


@icon("healers_kit")
def i_healers_kit(p):
    kit(p, PARCH, lambda d: poly(d, [(14.5, 12), (17.5, 12), (17.5, 16.5), (22, 16.5), (22, 19.5), (17.5, 19.5), (17.5, 24),
                                     (14.5, 24), (14.5, 19.5), (10, 19.5), (10, 16.5), (14.5, 16.5)]), RED)


@icon("thieves_tools")
def i_thieves_tools(p):
    d = p.layer(LEATHER)
    poly(d, [(4, 10), (28, 10), (28, 24), (4, 24)])
    d = p.layer(STEEL)
    for x in (9, 14, 19, 24):
        line(d, [(x, 6), (x, 20)], 1.4)
    d = p.layer(STEEL)
    line(d, [(24, 6), (26, 4)], 1.4)
    line(d, [(19, 6), (21, 7)], 1.4)


@icon("_family_kit")
def i_kit(p):
    kit(p, WOOD, lambda d: rect(d, 10, 16, 22, 19), GOLD)


@icon("_family_tools")
def i_tools(p):
    d = p.layer(WOOD)
    line(d, [(7, 27), (18, 13)], 2.6)
    d = p.layer(IRON)
    poly(d, rot([(14, 7), (25, 7), (25, 12), (14, 12)], 19.5, 9.5, 38))
    d = p.layer(STEEL)
    line(d, [(26, 27), (16, 15)], 1.8)


I["_category_tool"] = I["_family_tools"]


@icon("crowbar")
def i_crowbar(p):
    d = p.layer(IRON)
    line(d, [(7, 27), (23, 6)], 2.4)
    arc(d, 25.5, 8.5, 3.2, 200, 360, 2.4)


@icon("_family_hammer_tool")
def i_hammer_tool(p):
    d = p.layer(WOOD)
    line(d, [(8, 27), (19, 11)], 2.6)
    d = p.layer(IRON)
    poly(d, rot([(15, 6), (26, 6), (26, 11), (15, 11)], 20.5, 8.5, 35))


@icon("piton")
def i_piton(p):
    d = p.layer(IRON)
    poly(d, [(14, 5), (18, 5), (17, 26), (16, 29), (15, 26)])
    ring(d, 16, 6, 3.4, 1.4)


@icon("tinderbox")
def i_tinderbox(p):
    d = p.layer(WOOD)
    rect(d, 6, 14, 26, 26)
    d = p.layer(IRON)
    rect(d, 8, 9, 15, 14)
    d = p.layer(EMBER)
    star(d, 21, 9, 4, 1.4, n=4)


@icon("bedroll")
def i_bedroll(p):
    d = p.layer(CLOTH)
    ellipse(d, 16, 17, 12, 7)
    d = p.layer(LEATHER)
    rect(d, 9, 9.5, 11.5, 24.5)
    rect(d, 20.5, 9.5, 23, 24.5)
    d = p.layer(INK, outlined=False)
    ring(d, 25, 17, 3, 0.7)


@icon("rations")
def i_rations(p):
    d = p.layer(CANDLE)
    ellipse(d, 13, 19, 8, 6)
    d = p.layer(PARCH)
    rect(d, 17, 10, 27, 24)
    d = p.layer(LEATHER, outlined=False)
    line(d, [(17, 17), (27, 17)], 1)


@icon("waterskin")
def i_waterskin(p):
    d = p.layer(LEATHER)
    ellipse(d, 16, 19, 9, 9)
    rect(d, 13.5, 4, 18.5, 11)
    d = p.layer(DARKWOOD)
    rect(d, 13, 2.5, 19, 5.5)
    d = p.layer(SKY, outlined=False)
    ellipse(d, 13, 17, 2.2, 3)


@icon("mirror")
def i_mirror(p):
    d = p.layer(GOLD)
    ellipse(d, 15, 13, 8, 9)
    line(d, [(18, 21), (24, 28)], 3)
    d = p.layer(ICE, outlined=False)
    ellipse(d, 15, 13, 5.8, 6.8)
    shine(p, [(12, 10), (14, 8), (15, 9), (13, 11)])


@icon("manacles")
def i_manacles(p):
    d = p.layer(IRON)
    ring(d, 9, 18, 5.5, 2.4)
    ring(d, 23, 18, 5.5, 2.4)
    line(d, [(14, 17), (18, 17)], 1.6)


@icon("_family_key")
def i_key(p):
    d = p.layer(GOLD)
    ring(d, 10, 10, 5, 2.4)
    line(d, [(13.5, 13.5), (25, 25)], 2.4)
    line(d, [(21, 21), (24, 18)], 2)
    line(d, [(24, 24), (27, 21)], 2)


@icon("_family_book")
def i_book(p):
    d = p.layer(BLOOD)
    rect(d, 7, 6, 25, 27)
    d = p.layer(PARCH, outlined=False)
    rect(d, 9, 24, 25, 26)
    d = p.layer(GOLD, outlined=False)
    star(d, 16, 15, 4, 1.6, n=4)


@icon("_family_holy_symbol")
def i_holy_symbol(p):
    d = p.layer(SILVER)
    ring(d, 16, 14, 7, 2.6)
    line(d, [(16, 21), (16, 28)], 2.6)
    d = p.layer(GOLD)
    star(d, 16, 14, 3.4, 1.4, n=4)


@icon("_family_instrument")
def i_instrument(p):
    d = p.layer(WOOD)
    ellipse(d, 13, 20, 8, 7)
    line(d, [(17, 15), (26, 5)], 3)
    d = p.layer(DARKWOOD, outlined=False)
    circle(d, 13, 20, 2.4)
    d = p.layer(PARCH, outlined=False)
    line(d, [(9, 25), (25, 6)], 0.6)


@icon("_category_gear")
def i_gear(p):
    bag(p, fill=CLOTH, tie=LEATHER)
    d = p.layer(WOOD)
    line(d, [(20, 14), (27, 4)], 2)


@icon("_category_trinket")
def i_trinket(p):
    """A world's curio: a little keepsake on a thread."""
    d = p.layer(BLOOD, outlined=False)
    line(d, [(16, 3), (16, 10)], 0.9)
    d = p.layer(CANDLE)
    poly(d, [(16, 9), (24, 18), (16, 28), (8, 18)])
    d = p.layer(EMBER, outlined=False)
    poly(d, [(16, 13), (20, 18), (16, 23), (12, 18)])
    shine(p, [(13, 16), (16, 12), (16.5, 13), (13.8, 16.8)])


@icon("_generic")
def i_generic(p):
    """Anything else: a wrapped bundle."""
    d = p.layer(CLOTH)
    poly(d, [(6, 12), (26, 12), (24, 27), (8, 27)])
    d = p.layer(LEATHER)
    poly(d, [(6, 12), (16, 6), (26, 12), (16, 15)])
    d = p.layer(EMBER, outlined=False)
    rect(d, 15, 12, 17, 27)


def draw(name):
    p = Pic()
    I[name](p)
    return p.render()


def _sha(path):
    with open(path, "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()


def main(argv):
    names = sorted(I)
    if "--list" in argv:
        print("\n".join(names))
        return 0
    os.makedirs(DEST, exist_ok=True)
    if "--check" in argv:
        missing = [n for n in names if not os.path.exists(os.path.join(DEST, n + ".png"))]
        print("missing: %s" % ", ".join(missing) if missing else "all %d item icons present" % len(names))
        return 1 if missing else 0
    record = {}
    if os.path.exists(RECORD):
        with open(RECORD) as f:
            record = json.load(f).get("files", {})
    out = {}
    kept = []
    drawn = 0
    for n in names:
        path = os.path.join(DEST, n + ".png")
        if os.path.exists(path) and (n not in record or record[n] != _sha(path)):
            kept.append(n)   # the owner's (or someone's) file: never overwritten
            continue
        draw(n).save(path, optimize=True)
        out[n] = _sha(path)
        drawn += 1
    for n, h in record.items():
        if n not in out and n not in kept and os.path.exists(os.path.join(DEST, n + ".png")):
            out[n] = h
    with open(RECORD, "w") as f:
        f.write('{\n "_note": "Item icons drawn by scripts/make-item-icons.py (original stand-ins, own work). '
                'A file whose sha256 differs from its entry is the owner\'s and is never redrawn.",\n "files": {\n')
        f.write(",\n".join('  "%s": "%s"' % (k, out[k]) for k in sorted(out)))
        f.write("\n }\n}\n")
    print("drew %d item icons into %s%s" % (drawn, os.path.relpath(DEST, ROOT), (" (kept the owner's: %s)" % ", ".join(kept)) if kept else ""))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
