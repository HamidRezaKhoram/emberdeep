#!/usr/bin/env python3
"""Writes PLACEHOLDER art and sound so the game can be developed before the real
content exists. Standard library only; the output is the same on every run.

    scripts/make-placeholders.py          write missing files (never overwrites) and
                                          refresh game/audio/STANDINS.json
    scripts/make-placeholders.py --list   each file: generated, stand-in or the owner's

To replace one, save your own file over it (docs/ASSETS.md). A sound is skipped if a
file of that name exists in any format (step.ogg keeps step.wav from being written);
to use .ogg over an existing .wav, delete the .wav too: .wav is looked up first.
Sound effects are levelled to the loudness targets in scripts/audio_levels.py.
"""
import io
import math
import random
import struct
import sys
import wave
import zlib
from pathlib import Path

import audio_levels
import biome_sounds

GAME = Path(__file__).resolve().parent.parent / "game"
S = 32          # tile size, px
RATE = 22050    # audio sample rate, Hz
CLEAR = (0, 0, 0, 0)


# --- images -------------------------------------------------------------------

class Img:
    def __init__(self, w=S, h=S, fill=CLEAR):
        self.w, self.h = w, h
        self.px = [[fill] * w for _ in range(h)]

    def rect(self, x, y, w, h, c):
        for j in range(max(y, 0), min(y + h, self.h)):
            for i in range(max(x, 0), min(x + w, self.w)):
                self.px[j][i] = c

    def oval(self, cx, cy, rx, ry, c):
        for j in range(self.h):
            for i in range(self.w):
                if ((i + 0.5 - cx) / rx) ** 2 + ((j + 0.5 - cy) / ry) ** 2 <= 1:
                    self.px[j][i] = c

    def speckle(self, seed, count, colors):
        rng = random.Random(seed)
        for _ in range(count):
            x, y = rng.randrange(self.w), rng.randrange(self.h)
            if self.px[y][x][3]:
                self.px[y][x] = rng.choice(colors)

    def outline(self, c=(16, 12, 14, 255)):
        edge = [(x, y) for y in range(self.h) for x in range(self.w)
                if not self.px[y][x][3] and any(
                    0 <= x + dx < self.w and 0 <= y + dy < self.h and self.px[y + dy][x + dx][3]
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))]
        for x, y in edge:
            self.px[y][x] = c

    def paste(self, other, ox, oy):
        for y in range(other.h):
            for x in range(other.w):
                self.px[oy + y][ox + x] = other.px[y][x]

    def png(self):
        def chunk(tag, data):
            return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data))
        raw = b"".join(b"\0" + bytes(v for p in row for v in p) for row in self.px)
        return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", self.w, self.h, 8, 6, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


def rgb(h):
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), 255)


def floor(seed):
    im = Img(fill=rgb("3a3438"))
    im.speckle(seed, 90, [rgb("433c40"), rgb("332e32")])
    im.rect(0, 31, 32, 1, rgb("2c272b"))
    im.rect(31, 0, 1, 32, rgb("2c272b"))
    return im


def stone(seed):
    im = Img(fill=rgb("6b625c"))
    im.speckle(seed, 110, [rgb("776d66"), rgb("5f5751")])
    for row in range(4):
        im.rect(0, row * 8 + 7, 32, 1, rgb("4a433f"))
        for x in range(4 if row % 2 else 12, 32, 16):
            im.rect(x, row * 8, 1, 7, rgb("4a433f"))
    return im


def autotile():
    """4x4 sheet; piece m gets a lit or shadowed edge on each side with no wall."""
    sheet = Img(128, 128)
    for m in range(16):
        im = stone("auto%d" % m)
        for bit, box, c in ((1, (0, 0, 32, 3), "a1948a"), (2, (29, 0, 3, 32), "2a2523"),
                            (4, (0, 27, 32, 5), "2a2523"), (8, (0, 0, 3, 32), "a1948a")):
            if not m & bit:
                im.rect(*box, rgb(c))
        sheet.paste(im, m % 4 * S, m // 4 * S)
    return sheet


def door(is_open):
    im = floor("door")
    im.rect(0, 0, 5, 32, rgb("6b625c"))
    im.rect(27, 0, 5, 32, rgb("6b625c"))
    if is_open:
        im.rect(5, 0, 4, 32, rgb("8a5a30"))
    else:
        im.rect(5, 2, 22, 28, rgb("8a5a30"))
        for x in (10, 16, 22):
            im.rect(x, 2, 1, 28, rgb("5e3b1f"))
        for y in (7, 23):
            im.rect(5, y, 22, 2, rgb("3b3b40"))
        im.oval(22, 16, 2, 2, rgb("d9b24c"))
    return im


def door_kind(kind):
    """Closed doors that say what the party knows: a lock, a found trap, a found secret door."""
    if kind == "secret":
        im = stone("secret")
        for x in range(6, 26, 3):
            im.rect(x, 4, 2, 2, rgb("c9a25a"))
        for y in range(4, 28, 3):
            im.rect(6, y, 2, 2, rgb("c9a25a"))
            im.rect(24, y, 2, 2, rgb("c9a25a"))
        return im
    im = door(False)
    if kind == "locked":
        im.rect(12, 11, 8, 13, rgb("3b3b40"))
        im.oval(16, 15, 2, 2, rgb("1a1a1e"))
        im.rect(15, 16, 2, 5, rgb("1a1a1e"))
    elif kind == "trapped":
        for i in range(6, 26):
            im.rect(i - 1, i - 1, 3, 3, rgb("d8443a"))
            im.rect(31 - i - 1, i - 1, 3, 3, rgb("d8443a"))
    return im


def stairs():
    im = floor("stairs")
    for k in range(5):
        shade = 0x8a - k * 0x16
        im.rect(3 + k * 2, 3 + k * 5, 26 - k * 4, 4, (shade, shade - 8, shade - 14, 255))
        im.rect(3 + k * 2, 7 + k * 5, 26 - k * 4, 1, rgb("1e1a1c"))
    return im


def rubble():
    im = floor("rubble")
    rng = random.Random("rubble")
    for _ in range(14):
        x, y, r = rng.uniform(5, 27), rng.uniform(5, 27), rng.uniform(2.5, 6)
        im.oval(x, y + 1, r, r * 0.8, rgb("3f3935"))
        im.oval(x, y, r, r * 0.8, rgb(rng.choice(["756b64", "867b72", "655d57"])))
    return im


def eyes(im, x1, x2, y, c="ffd94a"):
    im.rect(x1, y, 2, 2, rgb(c))
    im.rect(x2, y, 2, 2, rgb(c))


def person(skin, body, eye="201418"):
    im = Img()
    im.rect(10, 15, 12, 11, rgb(body))
    im.rect(7, 16, 3, 8, rgb(skin))
    im.rect(22, 16, 3, 8, rgb(skin))
    im.rect(11, 26, 4, 5, rgb(body))
    im.rect(17, 26, 4, 5, rgb(body))
    im.oval(16, 10, 7, 7, rgb(skin))
    eyes(im, 13, 17, 9, eye)
    im.outline()
    return im


def hero():
    # greyscale: the game tints it with the player's color
    im = person("d8d8d8", "b0b0b0", "303030")
    im.rect(9, 2, 14, 5, rgb("f4f4f4"))     # helmet
    im.rect(26, 5, 2, 20, rgb("f4f4f4"))    # sword
    im.rect(23, 20, 8, 2, rgb("808080"))
    im.outline()
    return im


# --- hero layers (0.9.0: the paper doll, HeroLooks; docs/ASSETS.md "Hero layers") ---------
# Greyscale parts are tinted in the game (skin, hair, mark, cloak colour); coloured pixels
# (eyes, tusks, the outfits) are drawn as they are. Same layout as HeroLooks.stand_in().

G1, G2, G3 = "ececec", "b8b8b8", "8a8a8a"   # light, mid, shade (all grey: tinted)
# 0.10.0 (the looks review, docs/DESIGN_NOTES.md): a grey pixel at alpha 254 is a highlight,
# tinted and then mixed toward white by HeroLooks, so black hair or a dark beard keeps its shape
# on deep skin and the dark floor; eyes carry a light catchlight so a face reads on any skin.
SHEEN = (236, 236, 236, 254)
CATCHLIGHT = "f2e8d4"
HORN, HORN_TIP = "5e4a44", "a08878"   # a Tiefling's horns: coloured, so never tinted


def face_eyes(im, y=9):
    eyes(im, 13, 17, y, "201418")
    im.rect(13, y, 1, 1, rgb(CATCHLIGHT))
    im.rect(17, y, 1, 1, rgb(CATCHLIGHT))


def layer_body(species):
    im = Img()
    wide = 1 if species in ("dwarf", "goliath", "orc", "dragonborn") else 0
    if species == "tiefling":                            # a tail behind the right leg (under the outfit)
        im.rect(21, 27, 3, 2, rgb(G2))
        im.rect(23, 24, 2, 3, rgb(G2))
        im.rect(24, 22, 2, 2, rgb(G3))
    im.rect(14, 15, 4, 2, rgb(G2))                       # neck
    im.rect(7 - wide, 17, 3 + wide, 7, rgb(G1))          # hands and forearms (broad folk: a wider arm, still touching the torso)
    im.rect(22, 17, 3 + wide, 7, rgb(G1))
    im.oval(16, 10, 7, 7, rgb(G1))                       # head (one size, so every hair style fits every head)
    # 0.10.0: no jaw shade (a multiplied shade read as a grey beard on fair skin)
    if species == "elf":
        im.rect(7, 6, 2, 4, rgb(G1))
        im.rect(23, 6, 2, 4, rgb(G1))
    if species == "gnome":
        im.rect(15, 10, 2, 3, rgb(G2))                   # a round nose
    if species == "goliath":
        im.rect(10, 7, 12, 1, rgb(G2))                   # a heavy brow
    if species == "dragonborn":
        im.rect(11, 12, 10, 4, rgb(G2))                  # a broad snout, a shade darker
        im.rect(12, 11, 8, 1, rgb(G1))                   # its ridge catches the light
        im.rect(13, 12, 1, 1, rgb(G3))                   # nostrils
        im.rect(18, 12, 1, 1, rgb(G3))
        im.rect(12, 15, 8, 1, rgb(G3))                   # the mouth's line
        im.rect(11, 8, 3, 1, rgb(G2))                    # a hard brow over each eye
        im.rect(18, 8, 3, 1, rgb(G2))
        for x, y in ((8, 18), (23, 19), (9, 21), (22, 22)):
            im.rect(x, y, 1, 1, rgb(G2))                 # scales on the forearms
    face_eyes(im)
    if species == "orc":
        im.rect(13, 14, 1, 2, rgb("f0e6c8"))             # tusks: kept white
        im.rect(18, 14, 1, 2, rgb("f0e6c8"))
    im.outline()
    return im


def layer_outfit(cls):
    colors = {"fighter": ("9aa0aa", "6c717a", "d8d8e0"), "rogue": ("5c4634", "3e2f24", "a08060"),
              "cleric": ("ded4ae", "a8a07e", "e8c048"), "wizard": ("4a5296", "323866", "c8b070")}
    main, dark, extra = colors.get(cls, ("7a6a55", "5a4a3a", "c0a080"))
    im = Img()
    im.rect(10, 16, 12, 10, rgb(main))                   # torso
    im.rect(10, 22, 12, 2, rgb(dark))                    # belt
    im.rect(11, 26, 4, 5, rgb(dark))                     # legs
    im.rect(17, 26, 4, 5, rgb(dark))
    if cls == "fighter":
        im.rect(9, 16, 14, 3, rgb(extra))                # pauldrons
        im.rect(26, 6, 2, 19, rgb("e4e4ea"))             # sword
        im.rect(24, 20, 6, 2, rgb("7a5a2a"))
    elif cls == "rogue":
        im.rect(9, 15, 14, 2, rgb(dark))                 # hood's collar
        im.rect(25, 18, 1, 7, rgb("c8c8d0"))             # dagger
        im.rect(24, 22, 3, 1, rgb(extra))
    elif cls == "cleric":
        im.rect(14, 17, 4, 5, rgb(extra))                # the holy symbol on the tabard
        im.rect(25, 15, 3, 4, rgb("8a8a92"))             # mace
        im.rect(26, 19, 1, 7, rgb("6a4a2a"))
    elif cls == "wizard":
        im.rect(9, 24, 14, 6, rgb(main))                 # the robe to the ankles
        im.rect(26, 4, 2, 26, rgb("7a5a3a"))             # staff
        im.oval(27, 4, 2, 2, rgb("8ad0ff"))
    im.outline()
    return im


def layer_cloak():
    im = Img()
    im.rect(8, 15, 16, 14, rgb(G2))
    im.rect(7, 24, 18, 6, rgb(G2))
    im.rect(8, 15, 2, 15, rgb(G3))                       # folds
    im.rect(22, 15, 2, 15, rgb(G3))
    im.outline()
    return im


def layer_hair(style):
    im = Img()
    if style == "cropped":
        im.oval(16, 6, 7, 3, rgb(G1))
        im.rect(12, 4, 5, 1, SHEEN)
    elif style == "long":
        im.oval(16, 6, 8, 4, rgb(G1))
        im.rect(8, 6, 3, 12, rgb(G1))
        im.rect(21, 6, 3, 12, rgb(G1))
        im.rect(12, 3, 5, 1, SHEEN)
        im.rect(9, 8, 1, 7, SHEEN)
    elif style == "braid":
        im.oval(16, 6, 7, 3, rgb(G1))
        im.rect(22, 7, 2, 13, rgb(G2))
        for y in range(9, 20, 3):
            im.rect(22, y, 2, 1, rgb(G3))
        im.rect(12, 4, 5, 1, SHEEN)
    elif style == "bun":
        im.oval(16, 6, 7, 3, rgb(G1))
        im.oval(16, 2, 3, 2, rgb(G2))
        im.rect(12, 4, 5, 1, SHEEN)
        im.rect(15, 1, 2, 1, SHEEN)
    elif style == "topknot":
        im.oval(16, 5, 5, 2, rgb(G1))
        im.rect(15, 0, 2, 4, rgb(G2))
        im.rect(13, 4, 3, 1, SHEEN)
    im.outline()
    im.rect(12, 9, 8, 7, CLEAR)   # 0.10.0: the face stays clear (the hair's outline used to cover the eyes' top row)
    return im


def layer_beard(beard):
    im = Img()
    if beard == "stubble":
        for x in range(12, 21, 2):
            im.rect(x, 14, 1, 2, rgb(G3))
        return im
    im.oval(16, 15, 5, 3, rgb(G1))
    im.rect(13, 15, 2, 1, SHEEN)
    if beard == "long_braid":
        im.rect(15, 17, 3, 8, rgb(G1))
        for y in range(19, 25, 2):
            im.rect(15, y, 3, 1, rgb(G3))
        im.rect(15, 18, 1, 1, SHEEN)
    im.outline()
    return im


def layer_horns(species):
    """0.10.0: drawn over the hair. A Tiefling's horns (coloured: never tinted), curving up and out
    from the temples, thick at the root; a Dragonborn's two backswept horns (grey: the colour of its
    scales, a lighter tip)."""
    im = Img()
    if species == "tiefling":
        shape = ((10, 4, 3, 1, HORN), (9, 3, 3, 1, HORN), (8, 2, 2, 1, HORN), (7, 1, 2, 1, HORN_TIP), (7, 0, 1, 1, HORN_TIP))
    elif species == "dragonborn":
        shape = ((11, 3, 2, 2, G2), (11, 1, 2, 2, G2), (12, 0, 1, 1, G1))
    else:
        return im
    for (px, py, w, h, c) in shape:
        im.rect(px, py, w, h, rgb(c) if isinstance(c, str) else c)
        im.rect(32 - px - w, py, w, h, rgb(c) if isinstance(c, str) else c)
    im.outline()
    return im


def layer_mark(mark):
    im = Img()
    if mark == "freckles":
        for x, y in ((12, 12), (13, 13), (14, 12), (18, 12), (19, 13), (20, 12)):
            im.rect(x, y, 1, 1, rgb(G3))
    elif mark == "scar":                                 # 0.10.0: below the hairline, beside the right eye (not over it)
        for i in range(6):
            im.rect(19 + i // 2, 7 + i, 1, 1, rgb(G2))
    elif mark == "woad":                                 # two stripes under each eye (the forehead's was under the hair)
        im.rect(10, 11, 4, 1, rgb(G2))
        im.rect(18, 11, 4, 1, rgb(G2))
        im.rect(11, 13, 2, 1, rgb(G2))
        im.rect(19, 13, 2, 1, rgb(G2))
    elif mark == "tattoo":                               # the world's sign on the left cheek, where hair never falls
        im.rect(11, 11, 1, 3, rgb(G2))
        im.rect(10, 12, 3, 1, rgb(G2))
    return im


def hero_layers():
    out = {}
    for sp in ("dwarf", "elf", "halfling", "human", "gnome", "goliath", "orc", "dragonborn", "tiefling"):
        out["tokens/layers/body/" + sp] = layer_body(sp)
    for sp in ("dragonborn", "tiefling"):
        out["tokens/layers/horns/" + sp] = layer_horns(sp)
    for cls in ("fighter", "rogue", "cleric", "wizard"):
        out["tokens/layers/outfit/" + cls] = layer_outfit(cls)
    out["tokens/layers/cloak/cloak"] = layer_cloak()
    for st in ("cropped", "long", "braid", "bun", "topknot"):
        out["tokens/layers/hair/" + st] = layer_hair(st)
    for b in ("stubble", "short", "long_braid"):
        out["tokens/layers/beard/" + b] = layer_beard(b)
    for m in ("freckles", "scar", "woad", "tattoo"):
        out["tokens/layers/mark/" + m] = layer_mark(m)
    return out


def beast(fur, belly, eye, ear):
    im = Img()
    im.oval(14, 20, 11, 7, rgb(fur))
    im.oval(14, 23, 8, 3, rgb(belly))
    im.oval(23, 14, 7, 6, rgb(fur))
    im.rect(19, 5, 3, ear, rgb(fur))
    im.rect(25, 5, 3, ear, rgb(fur))
    for x in (6, 11, 17, 21):
        im.rect(x, 24, 3, 6, rgb(fur))
    eyes(im, 22, 26, 12, eye)
    im.outline()
    return im


def monsters():
    rat = beast("8b6f62", "b99b8c", "ff5040", 4)
    for x in range(1, 6):
        rat.rect(x, 23 - x, 1, 2, rgb("d99a94"))    # tail
    goblin = person("6fa346", "6b4a2b", "ffd94a")
    for x, w in ((4, 6), (22, 6)):
        goblin.rect(x, 8, w, 3, rgb("6fa346"))      # ears
    goblin.outline()
    skeleton = person("e6e0cc", "4a4550")
    for y in (17, 20, 23):
        skeleton.rect(11, y, 10, 1, rgb("e6e0cc"))  # ribs
    zombie = person("8fa58a", "55604a", "e8e8c0")
    zombie.rect(2, 16, 8, 3, rgb("8fa58a"))         # outstretched arm
    zombie.rect(17, 19, 4, 4, rgb("6e2a2a"))
    zombie.outline()
    return {"giant_rat": rat, "goblin": goblin, "skeleton": skeleton, "zombie": zombie,
            "wolf": beast("7d828c", "c4c8d0", "ffd94a", 6), **more_monsters()}


def crawler(shell, leg, eye, segments, legs):
    # a long many-legged body seen from above: centipedes, spiders
    im = Img()
    for i in range(segments):
        x = 6 + i * (20 / max(segments - 1, 1))
        for dy in (-1, 1):
            for k in range(legs):
                im.rect(int(x) - 1 + k, 16 + dy * 6 - (1 if dy < 0 else 0), 1, 4 if dy > 0 else 4, rgb(leg))
        im.oval(x, 16, 4.5 if segments > 2 else 8, 4.5 if segments > 2 else 7, rgb(shell))
    eyes(im, 25, 25, 13, eye)
    im.rect(25, 18, 2, 2, rgb(eye))
    im.outline()
    return im


def spider():
    im = Img()
    leg = rgb("6a6270")
    for i, y in enumerate((9, 13, 18, 22)):
        for side in (-1, 1):
            x0 = 16 + side * 5
            for k in range(9):
                im.rect(x0 + side * k, y + (k // 3) * (1 if i > 1 else -1), 1, 2, leg)
    im.oval(16, 20, 7, 8, rgb("2e2a30"))
    im.oval(16, 10, 5, 4, rgb("3a3440"))
    im.rect(12, 23, 8, 2, rgb("8a2a2a"))             # red mark
    eyes(im, 13, 17, 9, "ff3030")
    im.outline((120, 110, 130, 255))
    return im


def flyer(body, wing, eye, span=13):
    # wings spread wide: bats, stirges, darkmantles
    im = Img()
    im.oval(16, 16, span, 5, rgb(wing))
    for x in range(16 - span + 2, 16 + span - 1, 4):
        im.rect(x, 19, 2, 3, CLEAR)
    im.oval(16, 16, 5, 7, rgb(body))
    eyes(im, 13, 17, 13, eye)
    im.outline()
    return im


def blob(body, core, eye, square=False):
    # oozes and cubes
    im = Img()
    if square:
        im.rect(3, 4, 26, 25, rgb(body))
        im.rect(8, 10, 6, 5, rgb(core))              # a swallowed bone
        im.rect(18, 18, 7, 3, rgb(core))
    else:
        im.oval(16, 21, 13, 8, rgb(body))
        im.oval(13, 14, 7, 6, rgb(body))
        im.oval(20, 22, 4, 3, rgb(core))
        eyes(im, 11, 15, 13, eye)
    im.outline()
    return im


def more_monsters():
    kobold = person("b0603a", "6b4a2b", "ffd94a")
    kobold.rect(6, 6, 4, 4, rgb("b0603a"))           # horns
    kobold.rect(22, 6, 4, 4, rgb("b0603a"))
    kobold.rect(23, 20, 2, 8, rgb("b8bcc4"))         # dagger
    kobold.outline()
    cultist = person("d8b090", "5a1f2a", "201418")
    cultist.rect(8, 2, 16, 6, rgb("5a1f2a"))         # hood
    cultist.rect(24, 12, 5, 2, rgb("b8bcc4"))        # sickle
    cultist.outline()
    bandit = person("c89878", "4f5a3a", "201418")
    bandit.rect(9, 11, 14, 3, rgb("2a2a2a"))         # mask
    bandit.rect(25, 10, 2, 16, rgb("b8bcc4"))
    bandit.outline()
    grimlock = person("9aa0a8", "4a4038", "9aa0a8")  # no eyes to speak of
    grimlock.rect(24, 12, 4, 14, rgb("e6e0cc"))      # bone cudgel
    grimlock.outline()
    hobgoblin = person("c0603a", "3a4a6a", "ffd94a")
    hobgoblin.rect(9, 2, 14, 4, rgb("8a8f98"))       # helm
    hobgoblin.rect(26, 4, 2, 22, rgb("d0d4dc"))      # longsword
    hobgoblin.outline()
    ghoul = person("8a9a8a", "3a3430", "e83a3a")
    ghoul.rect(4, 22, 4, 4, rgb("e6e0cc"))           # claws
    ghoul.rect(24, 22, 4, 4, rgb("e6e0cc"))
    ghoul.outline()
    ghast = person("6a7a6e", "2a2420", "ff7a2a")
    ghast.rect(12, 14, 8, 2, rgb("6e2a2a"))
    ghast.outline()
    bugbear = person("a07040", "5a3a24", "ffd94a")
    bugbear.oval(16, 10, 9, 8, rgb("a07040"))        # big shaggy head
    eyes(bugbear, 12, 18, 9)
    bugbear.rect(26, 6, 3, 10, rgb("8a8f98"))        # hammer
    bugbear.outline()
    ogre = person("b09a6a", "6a5030", "201418")
    ogre.rect(6, 15, 20, 13, rgb("6a5030"))          # wide body
    ogre.rect(26, 4, 4, 18, rgb("7a5030"))           # greatclub
    ogre.outline()
    armor = person("8a8f98", "6a707a", "40c8ff")
    armor.rect(9, 3, 14, 12, rgb("8a8f98"))          # empty helm
    armor.rect(12, 8, 8, 2, rgb("101014"))
    armor.outline()
    shadow = Img()
    shadow.oval(16, 16, 10, 13, rgb("1c1a26"))
    shadow.rect(6, 24, 20, 6, rgb("1c1a26"))
    eyes(shadow, 12, 18, 11, "c0c8ff")
    shadow.outline((90, 90, 120, 255))
    return {
        "kobold_warrior": kobold, "cultist": cultist, "bandit": bandit, "grimlock": grimlock,
        "hobgoblin_warrior": hobgoblin, "ghoul": ghoul, "ghast": ghast, "bugbear_warrior": bugbear,
        "ogre": ogre, "animated_armor": armor, "shadow": shadow,
        "stirge": flyer("a04a3a", "7a3a30", "ffd94a", 10),
        "giant_bat": flyer("4a3a3a", "2e2424", "ff5040"),
        "darkmantle": flyer("3a3048", "2a2234", "c0c8ff", 11),
        "giant_centipede": crawler("8a4a2a", "c07a3a", "ffd94a", 5, 1),
        "giant_spider": spider(),
        "gray_ooze": blob("7a7e84", "a0a4aa", "e8e8c0"),
        "gelatinous_cube": blob("7ac8b4", "e6e0cc", "e8e8c0", square=True),
    }


def items():
    out = {}

    def add(name):
        out[name] = Img()
        return out[name]

    gold, steel, parch = rgb("e0b23c"), rgb("aab0ba"), rgb("d8c493")
    im = add("item")
    im.oval(16, 18, 7, 7, gold)
    im.oval(16, 18, 3, 3, rgb("fff0a8"))
    im = add("a_pouch_of_tarnished_coins")
    im.oval(15, 20, 8, 7, rgb("8a5a30"))
    im.rect(12, 9, 6, 5, rgb("8a5a30"))
    im.rect(11, 13, 8, 2, gold)
    im.oval(24, 25, 4, 4, gold)
    im = add("a_potion_of_healing")
    im.oval(16, 21, 8, 8, rgb("c8323c"))
    im.rect(13, 8, 6, 7, rgb("bcd8e0"))
    im.rect(13, 5, 6, 3, rgb("8a5a30"))
    im.rect(11, 18, 3, 3, rgb("ff9a9a"))
    im = add("a_rusted_key")
    im.oval(10, 16, 6, 6, rgb("a2562e"))
    im.oval(10, 16, 2.5, 2.5, CLEAR)
    im.rect(15, 15, 13, 3, rgb("a2562e"))
    im.rect(22, 18, 2, 4, rgb("a2562e"))
    im.rect(26, 18, 2, 5, rgb("a2562e"))
    im = add("a_torn_map_fragment")
    im.rect(7, 8, 18, 17, parch)
    im.rect(21, 8, 4, 4, CLEAR)
    im.rect(7, 22, 6, 3, CLEAR)
    for x, y in ((10, 12), (12, 14), (14, 15), (17, 16), (19, 18)):
        im.rect(x, y, 2, 1, rgb("7a3a2a"))
    im = add("a_silver_holy_symbol")
    im.rect(14, 8, 4, 19, steel)
    im.rect(8, 13, 16, 4, steel)
    im = add("a_coil_of_hempen_rope")
    im.oval(16, 18, 11, 9, rgb("b89a5a"))
    im.oval(16, 18, 7, 5.5, rgb("8f7640"))
    im.oval(16, 18, 3.5, 2.5, CLEAR)
    for im in out.values():
        im.outline()
    return out


def _line(im, x0, y0, x1, y1, c, w=2):
    """A thick straight stroke (for the status pictograms)."""
    n = int(max(abs(x1 - x0), abs(y1 - y0), 1)) * 2
    for k in range(n + 1):
        x = x0 + (x1 - x0) * k / n
        y = y0 + (y1 - y0) * k / n
        im.rect(int(round(x - w / 2)), int(round(y - w / 2)), w, w, c)


def _ring(im, cx, cy, r, c, w=2):
    for j in range(im.h):
        for i in range(im.w):
            d = ((i + 0.5 - cx) ** 2 + (j + 0.5 - cy) ** 2) ** 0.5
            if r - w <= d <= r:
                im.px[j][i] = c


# --- 0.12.0 biomes: region tiles and floor dressing -------------------------------------------

def _recolour_module():
    import importlib.util
    spec = importlib.util.spec_from_file_location("recolour_biome", Path(__file__).resolve().parent / "recolour-biome.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def region_tiles(base):
    """art/regions/<biome>/tiles/: the grey stand-in tiles above, recoloured into each biome's
    palette by scripts/recolour-biome.py's gradient map (Dead Cells' method)."""
    rb = _recolour_module()
    names = rb.TILES + getattr(rb, "FACES", [])   # 0.13.0 T5: the 2.5D faces too (not their normal maps)
    source = {n: base["tiles/" + n].px for n in names if "tiles/" + n in base}
    pal = rb.palettes()
    out = {}
    for b in rb.all_biomes():
        for n, px in rb.recolour_set(source, pal[b]["palette"]).items():
            im = Img(len(px[0]), len(px))
            im.px = px
            out["regions/%s/tiles/%s" % (b, n)] = im
    return out


def _g(v, a=255):
    """A grey: the map tints grey dressing pixels with the biome's accent (BiomeLook)."""
    return (v, v, v, a)


def _walk(im, rng, x, y, dx, dy, n, c, w=2, wobble=0.6):
    pts = []
    for _ in range(n):
        im.rect(int(x), int(y), w, w, c)
        pts.append((x, y))
        x += dx + rng.uniform(-wobble, wobble)
        y += dy + rng.uniform(-wobble, wobble)
        if not (0 <= x < S - 1 and 0 <= y < S - 1):
            break
    return pts


def dress_roots(seed):
    rng = random.Random("roots" + seed)
    im = Img()
    y0 = rng.uniform(6, 24)
    dark, mid = (54, 36, 22, 220), (98, 68, 42, 225)
    pts = _walk(im, rng, 0, y0 + 1, 1.0, rng.uniform(-0.3, 0.3), 22, dark, 3)
    _walk(im, rng, 0, y0, 1.0, rng.uniform(-0.3, 0.3), 22, mid, 2)
    for x, y in pts[4::6]:
        _walk(im, rng, x, y, rng.uniform(0.2, 0.8), rng.choice([-0.9, 0.9]), 7, mid, 1)
    return im


def dress_vines(seed):
    rng = random.Random("vines" + seed)
    im = Img()
    corner = rng.choice([(0, 0, 0.7, 1.0), (31, 0, -0.7, 1.0), (0, 31, 0.9, -0.8)])
    pts = _walk(im, rng, corner[0], corner[1], corner[2], corner[3], 20, _g(120, 210), 1, 0.5)
    for i, (x, y) in enumerate(pts[2::3]):
        side = 2 if i % 2 else -2
        im.oval(x + side, y, 1.8, 1.2, _g(176, 215))
    return im


def dress_rails(seed):
    """A short run of track across the tile (rooms lay it along a row, so tiles join up)."""
    im = Img()
    wood, iron, shine = (84, 58, 34, 225), (112, 96, 84, 235), (150, 134, 120, 235)
    for x in (1, 11, 21):
        im.rect(x, 8, 5, 16, wood)
        im.rect(x, 8, 5, 1, (110, 78, 48, 225))
    for y in (10, 20):
        im.rect(0, y, 32, 3, iron)
        im.rect(0, y, 32, 1, shine)
    return im


def dress_bones(seed):
    rng = random.Random("bones" + seed)
    im = Img()
    bone, shade = (150, 140, 120, 165), (96, 88, 74, 170)
    for _ in range(rng.randint(1, 2)):
        x0, y0 = rng.uniform(4, 14), rng.uniform(4, 26)
        x1, y1 = x0 + rng.uniform(7, 12), y0 + rng.uniform(-5, 5)
        _line(im, x0, y0, x1, y1, bone, 2)
        for x, y in ((x0, y0), (x1, y1)):
            im.oval(x, y - 1, 1.8, 1.8, bone)
            im.oval(x, y + 1, 1.8, 1.8, bone)
    if rng.random() < 0.5:
        sx, sy = rng.uniform(18, 26), rng.uniform(18, 26)
        im.oval(sx, sy, 3.5, 3, bone)
        im.rect(int(sx) - 2, int(sy), 1, 1, shade)
        im.rect(int(sx) + 1, int(sy), 1, 1, shade)
    return im


def dress_puddles(seed):
    rng = random.Random("puddles" + seed)
    im = Img()
    cx, cy = rng.uniform(9, 23), rng.uniform(9, 23)
    rx, ry = rng.uniform(6, 9), rng.uniform(3.5, 5)
    im.oval(cx, cy, rx, ry, _g(150, 130))
    im.oval(cx + 0.5, cy + 0.5, rx - 1.5, ry - 1.2, _g(96, 140))
    im.rect(int(cx - rx / 2), int(cy - ry / 2), 4, 1, _g(225, 180))
    im.rect(int(cx + rx / 3), int(cy + ry / 3), 2, 1, _g(200, 160))
    return im


def dress_mushrooms(seed):
    rng = random.Random("mushrooms" + seed)
    im = Img()
    bx, by = rng.choice([(6, 24), (24, 24), (6, 8), (24, 8)])
    for _ in range(rng.randint(2, 3)):
        x, y = bx + rng.uniform(-4, 4), by + rng.uniform(-3, 3)
        r = rng.uniform(2.0, 3.2)
        im.rect(int(x) - 1, int(y), 2, 3, (170, 160, 140, 190))
        im.oval(x, y, r, r * 0.7, _g(150, 200))
        im.rect(int(x - r) + 1, int(y + r * 0.5), int(r * 2) - 1, 1, _g(90, 200))
    return im


def dress_ice(seed):
    rng = random.Random("ice" + seed)
    im = Img()
    cx, cy = rng.uniform(8, 24), rng.uniform(8, 24)
    for _ in range(4):
        im.oval(cx + rng.uniform(-5, 5), cy + rng.uniform(-4, 4), rng.uniform(2.5, 5), rng.uniform(1.5, 3), _g(170, 110))
    for _ in range(3):
        im.rect(int(cx + rng.uniform(-6, 6)), int(cy + rng.uniform(-4, 4)), 1, 1, _g(235, 190))
    _line(im, cx - 4, cy - 2, cx + 3, cy + 2, _g(210, 140), 1)
    return im


def dress_kelp(seed):
    rng = random.Random("kelp" + seed)
    im = Img()
    for _ in range(rng.randint(2, 3)):
        x = rng.uniform(3, 28)
        y = 31.0
        phase = rng.uniform(0, 6.28)
        for k in range(rng.randint(10, 16)):
            im.rect(int(x + 1.6 * math.sin(phase + k * 0.6)), int(y), 2, 1, _g(140, 200))
            y -= 1
    return im


def dress_webs(seed):
    rng = random.Random("webs" + seed)
    im = Img()
    cx, cy = rng.choice([(0, 0), (31, 0), (0, 31), (31, 31)])
    sx, sy = (1 if cx == 0 else -1), (1 if cy == 0 else -1)
    col = _g(200, 120)
    for k in range(4):
        a = (k + 0.5) / 4 * math.pi / 2
        _line(im, cx, cy, cx + sx * 15 * math.cos(a), cy + sy * 15 * math.sin(a), col, 1)
    for r in (5, 9, 13):
        for k in range(12):
            a = k / 11 * math.pi / 2
            im.rect(int(cx + sx * r * math.cos(a)), int(cy + sy * r * math.sin(a)), 1, 1, col)
    return im


def dress_coal(seed):
    rng = random.Random("coal" + seed)
    im = Img()
    bx, by = rng.uniform(6, 26), rng.uniform(6, 26)
    for _ in range(rng.randint(4, 6)):
        x, y = bx + rng.uniform(-6, 6), by + rng.uniform(-5, 5)
        r = rng.uniform(1.4, 2.6)
        im.oval(x, y, r, r * 0.8, (44, 36, 32, 235))
        im.rect(int(x - r / 2), int(y - r / 2), 1, 1, (106, 94, 88, 235))
    return im


def dress_gold(seed):
    """Gold veins in the rock of the floor (not coins: a coin on the floor is an item)."""
    rng = random.Random("gold" + seed)
    im = Img()
    x, y = rng.uniform(2, 10), rng.uniform(4, 28)
    pts = _walk(im, rng, x, y, 1.0, rng.uniform(-0.5, 0.5), 18, (118, 88, 30, 165), 1, 0.7)
    for px_, py_ in pts[1::4]:
        im.rect(int(px_), int(py_) - 1, 2, 2, (170, 134, 52, 175))
    return im


def dress_salt(seed):
    rng = random.Random("salt" + seed)
    im = Img()
    bx, by = rng.uniform(6, 26), rng.uniform(6, 26)
    for _ in range(rng.randint(3, 5)):
        x, y = int(bx + rng.uniform(-6, 6)), int(by + rng.uniform(-5, 5))
        h = rng.randint(2, 4)
        im.rect(x, y - h, 2, h + 1, _g(160, 170))
        im.rect(x + 2, y - h + 1, 1, h, _g(110, 170))
    return im


DRESSING = {"roots": dress_roots, "vines": dress_vines, "rails": dress_rails, "bones": dress_bones,
            "puddles": dress_puddles, "mushrooms": dress_mushrooms, "ice": dress_ice, "kelp": dress_kelp,
            "webs": dress_webs, "coal": dress_coal, "gold": dress_gold, "salt": dress_salt}


def dressing():
    """art/dressing/<id>.png (and _2, _3): small original sprites the map draws on floor tiles
    from the seed (view only, BiomeLook). Grey pixels take the biome's accent; coloured ones
    (roots, rails, bones, coal, gold, mushroom stems) keep theirs."""
    out = {}
    for name, fn in DRESSING.items():
        count = 1 if name == "rails" else 3
        for v in range(count):
            out["dressing/" + name + ("" if v == 0 else "_%d" % (v + 1))] = fn(str(v))
    return out


STATUS = 24   # status icon size, px (art/ui/status/; StatusIcons scales them)


def status_icons():
    """Stand-in status icons, one per condition in data/rules/conditions.json: a dark disc,
    a ring in the condition's colour and a pictogram (the same shapes StatusIcons draws in code
    when a file is missing). Original drawings; the owner replaces them (or runs
    scripts/fetch-status-icons.py for game-icons.net's CC BY 3.0 set)."""
    import json
    data = json.loads((GAME / "data" / "rules" / "conditions.json").read_text())["conditions"]
    out = {}
    for cid, spec in data.items():
        col = rgb(spec.get("color", "c0c0c0"))
        im = Img(STATUS, STATUS)
        im.oval(12, 12, 11.5, 11.5, (16, 11, 13, 235))
        _ring(im, 12, 12, 11.5, col, 2)
        g = {
            "blinded": lambda: (_line(im, 6, 11, 18, 11, col), _line(im, 6, 6, 18, 17, col)),
            "frightened": lambda: (im.oval(8.5, 9.5, 2, 2.5, col), im.oval(15.5, 9.5, 2, 2.5, col), _ring(im, 12, 16, 3, col, 1.5)),
            "grappled": lambda: (_line(im, 6, 14, 18, 14, col), _line(im, 8, 7, 8, 14, col), _line(im, 12, 6, 12, 14, col), _line(im, 16, 7, 16, 14, col)),
            "incapacitated": lambda: (_ring(im, 12, 12, 6.5, col, 1), im.oval(12, 5.5, 2, 2, col), im.oval(6.5, 15, 2, 2, col), im.oval(17.5, 15, 2, 2, col)),
            "invisible": lambda: [im.rect(x, y, 2, 2, col) for x, y in ((11, 4), (16, 6), (19, 11), (16, 17), (11, 19), (6, 17), (3, 11), (6, 6))],
            "paralyzed": lambda: (_line(im, 15, 4, 9, 12, col), _line(im, 9, 12, 15, 12, col), _line(im, 15, 12, 9, 20, col)),
            "poisoned": lambda: (im.oval(12, 14.5, 5, 5, col), _line(im, 12, 5, 8, 12, col), _line(im, 12, 5, 16, 12, col), im.rect(10, 8, 4, 5, col)),
            "prone": lambda: (im.oval(6.5, 12.5, 2.5, 2.5, col), _line(im, 9, 13, 19, 13, col), _line(im, 4, 17, 20, 17, (col[0], col[1], col[2], 150), 1)),
            "restrained": lambda: (_ring(im, 9, 12, 4.5, col, 1.5), _ring(im, 15, 12, 4.5, col, 1.5)),
            "unconscious": lambda: (_line(im, 5, 6, 11, 6, col), _line(im, 11, 6, 5, 12, col), _line(im, 5, 12, 11, 12, col),
                                    _line(im, 13, 12, 18, 12, col, 1), _line(im, 18, 12, 13, 18, col, 1), _line(im, 13, 18, 18, 18, col, 1)),
        }
        g.get(cid, lambda: im.oval(12, 12, 4, 4, col))()
        out["ui/status/" + spec.get("icon", cid)] = im
    return out


# --- 0.13.0 T5: the 2.5D names (docs/ASSETS.md "The 2.5D art", DESIGN_NOTES 9.8) ---------------
# Wall, door, rubble and stair faces stand up from their square, 32 wide x 48 tall (the 2.5D
# board shows a 48 px face per 32 px of width at zoom 1). Standing tokens are 32x48 with the feet
# on the bottom row's centre, in standing/ beside today's square ones (which the top-down view keeps
# drawing). Original pixel art in the 0.1.0 style; the biomes' copies are recoloured below.

FACE_W, FACE_H = 32, 48
STAND_H = 48
STANDING = "standing/"   # standing/<stem>: the 2.5D picture of <stem> (a stand-in; the owner's tall <stem> wins)


def wall_face(seed):
    """A wall's front: stone courses 8 px high, a lit lip on top (light from the top-left), a
    shadow where it meets the floor. Greys, so recolour-biome.py's gradient map recolours it."""
    im = Img(FACE_W, FACE_H, rgb("5f5751"))
    im.speckle(seed, 160, [rgb("6b625c"), rgb("564f4a")])
    for row in range(6):
        y = row * 8 + 7
        im.rect(0, y, 32, 1, rgb("3f3935"))
        for x in range(4 if row % 2 else 12, 32, 16):
            im.rect(x, row * 8, 1, 7, rgb("3f3935"))
        im.rect(0, row * 8, 32, 1, rgb("6f665f"))     # each course's top catches a little light
    im.rect(0, 0, 32, 2, rgb("a1948a"))              # the lip under the wall's top
    im.rect(0, 2, 32, 1, rgb("776d66"))
    im.rect(0, 45, 32, 3, rgb("2a2523"))             # where the wall meets the floor
    return im


def _wood_leaf(im, x0, y0, w, h):
    im.rect(x0, y0, w, h, rgb("8a5a30"))
    for x in range(x0 + 5, x0 + w - 1, 5):
        im.rect(x, y0, 1, h, rgb("5e3b1f"))
    for y in (y0 + 6, y0 + h - 9):
        im.rect(x0, y, w, 2, rgb("3b3b40"))


def door_face(kind):
    """A door seen from the front in its wall: a stone frame and lintel, the leaf (closed, locked,
    trapped), the doorway open with the leaf swung back, or the dotted outline of a secret door."""
    im = wall_face("door_" + kind)
    x0, y0, w = 6, 9, 20
    if kind == "secret":
        for x in range(x0, x0 + w + 1, 3):
            im.rect(x, y0, 2, 2, rgb("c9a25a"))
        for y in range(y0, 45, 3):
            im.rect(x0, y, 2, 2, rgb("c9a25a"))
            im.rect(x0 + w, y, 2, 2, rgb("c9a25a"))
        return im
    im.rect(x0 - 2, y0 - 3, w + 4, 3, rgb("776d66"))   # the lintel
    im.rect(x0 - 2, y0, 2, 45 - y0, rgb("4a433f"))     # the frame's posts
    im.rect(x0 + w, y0, 2, 45 - y0, rgb("4a433f"))
    if kind == "open":
        im.rect(x0, y0, w, 48 - y0, CLEAR)               # the doorway: the floor behind shows
        im.rect(x0, y0, 4, 48 - y0, rgb("8a5a30"))       # the leaf, swung back against the frame
        im.rect(x0 + 3, y0, 1, 48 - y0, rgb("5e3b1f"))
        return im
    _wood_leaf(im, x0, y0, w, 48 - y0)
    im.oval(x0 + w - 4, 30, 2, 2, rgb("d9b24c"))       # the handle
    if kind == "locked":
        im.rect(x0 + 6, 24, 8, 12, rgb("3b3b40"))
        im.oval(x0 + 10, 28, 2, 2, rgb("1a1a1e"))
        im.rect(x0 + 9, 29, 2, 5, rgb("1a1a1e"))
    elif kind == "trapped":
        for i in range(14):
            im.rect(x0 + 2 + i, y0 + 10 + i, 3, 3, rgb("d8443a"))
            im.rect(x0 + w - 4 - i, y0 + 10 + i, 3, 3, rgb("d8443a"))
    return im


def stairs_face():
    """The stairs down seen from the front: an archway in the wall, steps falling away into the dark."""
    im = wall_face("stairs")
    im.rect(4, 8, 24, 40, rgb("1e1a1c"))
    im.rect(2, 5, 28, 3, rgb("776d66"))
    for k in range(6):                                 # nearest step lowest and widest, lighter
        shade = 0x8a - k * 0x12
        y = 44 - k * 6
        im.rect(5 + k, y, 22 - 2 * k, 3, (shade, shade - 8, shade - 14, 255))
        im.rect(5 + k, y + 3, 22 - 2 * k, 1, rgb("141012"))
    return im


def rubble_face():
    """A heap of fallen stones filling a doorway, piled higher in the middle; clear above."""
    im = Img(FACE_W, FACE_H)
    rng = random.Random("rubble_face")
    for _ in range(26):
        x = rng.uniform(4, 28)
        top = 14 + abs(x - 16) * 0.9
        y, r = rng.uniform(top, 44), rng.uniform(2.5, 5.5)
        im.oval(x, y + 1, r, r * 0.8, rgb("3f3935"))
        im.oval(x, y, r, r * 0.8, rgb(rng.choice(["756b64", "867b72", "655d57"])))
    im.rect(0, 46, 32, 2, rgb("2a2523"))
    im.outline()
    return im


def _height_of_face(im):
    """A height field from a face's greys: mortar and dark pixels sit low (for its normal map)."""
    return [[(sum(p[:3]) / 765.0 if p[3] else 0.0) for p in row] for row in im.px]


def normal_map(im, strength=2.5):
    """A tangent-space normal map (OpenGL style, Godot's: green is up) from a face's lightness."""
    h = _height_of_face(im)
    out = Img(im.w, im.h)
    for y in range(im.h):
        for x in range(im.w):
            dx = h[y][min(x + 1, im.w - 1)] - h[y][max(x - 1, 0)]
            dy = h[min(y + 1, im.h - 1)][x] - h[max(y - 1, 0)][x]
            nx, ny, nz = -dx * strength, dy * strength, 1.0
            n = math.sqrt(nx * nx + ny * ny + nz * nz)
            out.px[y][x] = (int(round((nx / n * 0.5 + 0.5) * 255)), int(round((ny / n * 0.5 + 0.5) * 255)),
                            int(round((nz / n * 0.5 + 0.5) * 255)), 255 if im.px[y][x][3] else 0)
    return out


def faces():
    """tiles/<name>_face.png: every 2.5D face, and the plain wall faces' normal maps."""
    out = {"tiles/wall_face": wall_face("a"), "tiles/wall_face_2": wall_face("b"),
           "tiles/door_closed_face": door_face("closed"), "tiles/door_open_face": door_face("open"),
           "tiles/door_locked_face": door_face("locked"), "tiles/door_trapped_face": door_face("trapped"),
           "tiles/door_secret_face": door_face("secret"), "tiles/stairs_down_face": stairs_face(),
           "tiles/rubble_face": rubble_face()}
    out["tiles/wall_face_n"] = normal_map(out["tiles/wall_face"])
    out["tiles/wall_face_2_n"] = normal_map(out["tiles/wall_face_2"])
    return out


# Standing tokens. A figure (people, the walking dead, armour) is stretched below the head: rows
# 0-15 of the square token stay as they are (the face reads the same in both views), rows 16-31
# are each drawn twice, so the body and legs reach the 48th row, and boots are added. A flyer
# hovers: the square token at the top, its shadow on the floor under it. Anything low or seen from
# above (beasts, crawlers, oozes, swarms, crabs) has no standing file: its square token stands as a
# card, as the 2.5D spec allows (so the owner's own square drawing shows in both views at once).
STAND_HEAD = 16
FIGURES = ["goblin", "skeleton", "zombie", "kobold_warrior", "cultist", "bandit", "grimlock",
           "hobgoblin_warrior", "ghoul", "ghast", "bugbear_warrior", "ogre", "animated_armor", "shadow",
           "sahuagin"]
FLYERS = ["stirge", "giant_bat", "darkmantle", "specter", "ice_mephit", "steam_mephit"]
BOOT = "4e3a2a"


def stand_rows(y):
    """The square token's row drawn at standing row y (0..47)."""
    return y if y < STAND_HEAD else STAND_HEAD + (y - STAND_HEAD) // 2


def stretched(im, boots=False):
    out = Img(FACE_W, STAND_H)
    for y in range(STAND_H):
        out.px[y] = list(im.px[stand_rows(y)])
    if boots:   # each leg's last two rows in a boot's colour (kept as drawn: not grey, never tinted)
        cols = [x for x in range(out.w) if out.px[STAND_H - 3][x][3] and out.px[STAND_H - 3][x][:3] != (16, 12, 14)]
        for y in (STAND_H - 3, STAND_H - 2):
            for x in cols:
                out.px[y][x] = rgb(BOOT)
    return out


def hovering(im):
    out = Img(FACE_W, STAND_H)
    out.paste(im, 0, 0)
    for j in range(STAND_H - 6, STAND_H):   # a dark oval on the floor under it
        for i in range(FACE_W):
            if ((i + 0.5 - 16) / 9) ** 2 + ((j + 0.5 - (STAND_H - 3)) / 2.6) ** 2 <= 1:
                out.px[j][i] = (12, 10, 14, 200)
    return out


def _creature_tokens():
    import importlib.util
    spec = importlib.util.spec_from_file_location("make_creature_tokens", Path(__file__).resolve().parent / "make-creature-tokens.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod.tokens()


def standing_tokens(files):
    """standing/<stem>: the 2.5D stand-ins of the square tokens in `files` (and of
    make-creature-tokens.py's creatures), every paper-doll layer and the grey hero."""
    out = {}
    squares = {k[len("monsters/"):]: v for k, v in files.items() if k.startswith("monsters/")}
    for key, im in _creature_tokens().items():
        squares.setdefault(key, im)
    for key in sorted(squares):
        if key in FIGURES:
            out[STANDING + "monsters/" + key] = stretched(squares[key], boots=True)
        elif key in FLYERS:
            out[STANDING + "monsters/" + key] = hovering(squares[key])
    out[STANDING + "tokens/hero"] = stretched(files["tokens/hero"], boots=True)
    for k, im in files.items():
        if k.startswith("tokens/layers/"):
            # every layer through the same rows, so they still line up; the outfit carries the boots
            out[STANDING + k] = stretched(im, boots=k.startswith("tokens/layers/outfit/"))
    return out


def art():
    files = {"tiles/floor": floor("a"), "tiles/floor_2": floor("b"), "tiles/floor_3": floor("c"),
             "tiles/wall": stone("a"), "tiles/wall_2": stone("b"), "tiles/wall_autotile": autotile(),
             "tiles/door_closed": door(False), "tiles/door_open": door(True),
             "tiles/rubble": rubble(), "tokens/hero": hero(),
             "tiles/door_locked": door_kind("locked"), "tiles/door_trapped": door_kind("trapped"),
             "tiles/door_secret": door_kind("secret"), "tiles/stairs_down": stairs()}
    files.update({"monsters/" + k: v for k, v in monsters().items()})
    files.update({"items/" + k: v for k, v in items().items()})
    files.update(status_icons())
    files.update(hero_layers())
    files.update(faces())               # 0.13.0 T5: the 2.5D faces (and the wall faces' normal maps)
    files.update(region_tiles(files))   # 0.12.0 T3: each biome's tiles, recoloured (0.13.0: and faces)
    files.update(dressing())
    files.update(standing_tokens(files))   # 0.13.0 T5: standing tokens, standing/<stem>
    return {"art/%s.png" % k: v.png() for k, v in files.items()}


# --- sound --------------------------------------------------------------------

def wav(samples):
    buf = io.BytesIO()
    with wave.open(buf, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s)) * 32767)) for s in samples))
    return buf.getvalue()


def tone(freq, secs, vol=0.3, slide=1.0, shape="sine"):
    """A note with a quick attack and fading tail; `slide` bends the end pitch."""
    n = int(secs * RATE)
    out, phase = [], 0.0
    for i in range(n):
        t = i / n
        phase += freq * (1 + (slide - 1) * t) / RATE
        v = math.sin(2 * math.pi * phase)
        if shape == "square":
            v = 0.5 if v >= 0 else -0.5
        out.append(v * vol * min(1, i / 150) * (1 - t) ** 1.5)
    return out


def noise(seed, secs, vol=0.3, smooth=0.5):
    """Fading noise; higher `smooth` sounds duller."""
    rng, n, last, out = random.Random(seed), int(secs * RATE), 0.0, []
    for i in range(n):
        last = last * smooth + rng.uniform(-1, 1) * (1 - smooth)
        out.append(last * vol * min(1, i / 60) * (1 - i / n) ** 2)
    return out


def seq(*parts):
    return [s for p in parts for s in p]


def mix(*parts):
    out = [0.0] * max(len(p) for p in parts)
    for p in parts:
        for i, s in enumerate(p):
            out[i] += s
    return out


def sfx():
    def notes(freqs, secs=0.11, shape="sine", vol=0.3):
        return seq(*[tone(f, secs, vol, shape=shape) for f in freqs])

    return {
        "step": noise("step", 0.07, 0.5, 0.85),
        "door_open": mix(tone(110, 0.45, 0.25, 1.6, "square"), noise("door", 0.45, 0.3, 0.9)),
        "door_blocked": mix(noise("rubble", 0.5, 0.9, 0.9), tone(70, 0.3, 0.4, 0.6)),
        "door_locked": mix(tone(140, 0.12, 0.3, 1.0, "square"), noise("rattle", 0.25, 0.4, 0.4)),
        "lock_picked": notes([1175, 1568], 0.05, vol=0.25),
        "door_forced": mix(noise("crash", 0.5, 0.9, 0.85), tone(60, 0.4, 0.5, 0.5)),
        "trap_triggered": seq(noise("snap", 0.05, 0.8, 0.1), tone(300, 0.3, 0.35, 0.3, "square")),
        "trap_found": notes([440, 660], 0.09, vol=0.22),
        "trap_disarmed": notes([660, 880, 1175], 0.06, vol=0.2),
        "secret_found": notes([523, 659, 784, 1047], 0.09, vol=0.22),
        "search": noise("search", 0.3, 0.25, 0.7),
        "descend": seq(*[mix(noise("st%d" % i, 0.09, 0.4, 0.85), tone(220 - i * 25, 0.09, 0.2)) for i in range(6)]),
        "combat_start": notes([196, 196, 294], 0.16, "square"),
        "combat_end": notes([392, 494, 587], 0.16),
        "turn_start": notes([660, 880], 0.08, vol=0.2),
        "attack_hit": mix(noise("hit", 0.16, 0.8, 0.5), tone(150, 0.16, 0.4, 0.5)),
        "attack_miss": noise("miss", 0.2, 0.3, 0.2),
        "attack_crit": seq(noise("crit", 0.08, 0.8, 0.3), notes([880, 1175], 0.14, "square", 0.25)),
        "monster_hit": mix(noise("mhit", 0.2, 0.7, 0.75), tone(95, 0.22, 0.45, 0.6)),
        "monster_miss": noise("mmiss", 0.18, 0.35, 0.6),
        "monster_die": tone(220, 0.55, 0.35, 0.25, "square"),
        "hero_down": notes([330, 247, 165], 0.18),
        "hero_die": notes([220, 208, 196, 147], 0.3),
        "death_save_success": notes([523, 784]),
        "death_save_fail": notes([233, 175], 0.2, "square", 0.25),
        "check_success": notes([587, 740, 880], 0.08),
        "check_fail": notes([370, 277], 0.14),
        "pickup": notes([988, 1319], 0.07),
        "woke": tone(180, 0.3, 0.35, 2.2, "square"),
        "lost_track": tone(420, 0.35, 0.2, 0.6),
        "stabilized": notes([440, 440, 554], 0.1),
        "revived": notes([392, 523, 659, 784], 0.1),
        "healed": mix(notes([523, 659, 784, 1047], 0.07, vol=0.22), noise("bubble", 0.28, 0.12, 0.3)),
        "gm_speak": noise("quill", 0.25, 0.25, 0.1),
        "dice_roll": clatter(),
        "attack_fumble": seq(noise("fumble", 0.12, 0.35, 0.3), tone(196, 0.3, 0.3, 0.55, "square")),
        # variants of the most-heard sounds (scripts/sound-census.sh), so they don't repeat exactly
        "step_2": noise("step2", 0.075, 0.5, 0.88),
        "step_3": noise("step3", 0.065, 0.5, 0.82),
        "attack_hit_2": mix(noise("hit2", 0.15, 0.8, 0.55), tone(135, 0.15, 0.4, 0.5)),
        "attack_hit_3": mix(noise("hit3", 0.17, 0.8, 0.45), tone(165, 0.17, 0.4, 0.55)),
        "monster_hit_2": mix(noise("mhit2", 0.21, 0.7, 0.8), tone(85, 0.22, 0.45, 0.6)),
        "monster_hit_3": mix(noise("mhit3", 0.19, 0.7, 0.7), tone(105, 0.2, 0.45, 0.55)),
        "monster_miss_2": noise("mmiss2", 0.2, 0.35, 0.55),
        "dice_roll_2": clatter("dice2"),
        "dice_roll_3": clatter("dice3"),
        "door_open_2": mix(tone(98, 0.5, 0.25, 1.5, "square"), noise("door2", 0.5, 0.3, 0.9)),
        "woke_2": tone(160, 0.32, 0.35, 2.4, "square"),
        "your_turn": notes([784, 988, 1319], 0.08, vol=0.22),
        "launch_shot": seq(noise("twang", 0.02, 0.6, 0.2), tone(240, 0.16, 0.3, 0.7, "square")),
        "launch_spell": mix(noise("whoosh", 0.28, 0.3, 0.7), tone(330, 0.28, 0.15, 2.6)),
        # menu sounds (UiSounds): soft wooden knocks and small chimes
        "ui_hover": tone(1760, 0.03, 0.2),
        "ui_click": mix(noise("knock", 0.03, 0.5, 0.5), tone(880, 0.05, 0.25)),
        "ui_click_2": mix(noise("knock2", 0.03, 0.5, 0.5), tone(820, 0.05, 0.25)),
        "ui_confirm": notes([660, 990], 0.07, vol=0.25),
        "ui_back": notes([740, 554], 0.07, vol=0.25),
        "ui_open": mix(tone(392, 0.18, 0.2, 1.8), noise("page", 0.18, 0.15, 0.6)),
        "ui_close": mix(tone(698, 0.16, 0.2, 0.55), noise("page2", 0.16, 0.15, 0.6)),
        "ui_error": seq(tone(185, 0.08, 0.3, 1.0, "square"), [0.0] * int(0.04 * RATE), tone(175, 0.1, 0.3, 1.0, "square")),
        "ui_ping": mix(tone(1319, 0.4, 0.22), tone(2637, 0.25, 0.06)),
        # 0.10.0 T3: map pings (scripts/view/pings.gd), short and distinct per kind
        "ping": mix(tone(988, 0.22, 0.22), tone(1976, 0.16, 0.05)),
        "ping_foe": notes([784, 587], 0.09, "square", 0.18),
        "ping_open": mix(notes([659, 880], 0.08, vol=0.22), noise("pingdoor", 0.16, 0.1, 0.8)),
        "ping_go": notes([880, 1175], 0.08, vol=0.22),
        "ping_help": notes([988, 784, 988], 0.08, vol=0.22),
        "ping_careful": seq(tone(1047, 0.07, 0.2, 1.0, "square"), [0.0] * int(0.05 * RATE), tone(1047, 0.07, 0.2, 1.0, "square")),
    }


def spell_sfx():
    """0.8.0 (T5): conditions on and off, a cast per school of magic, concentration broken,
    creature traits, Heroic Inspiration, and the curated spells' launch and impact."""
    def notes(freqs, secs=0.11, shape="sine", vol=0.3):
        return seq(*[tone(f, secs, vol, shape=shape) for f in freqs])

    def shimmer(seed, base, secs=0.5, vol=0.12, n=5):
        rng = random.Random(seed)
        return mix(*[seq([0.0] * int(i * 0.05 * RATE), tone(base * rng.choice([1, 1.5, 2, 2.5, 3]), secs, vol, 1.02))
                     for i in range(n)])

    def wobble(freq, secs, vol=0.2, depth=0.03, rate=7.0):
        n, out, phase = int(secs * RATE), [], 0.0
        for i in range(n):
            t = i / n
            phase += freq * (1 + depth * math.sin(2 * math.pi * rate * i / RATE)) / RATE
            out.append(math.sin(2 * math.pi * phase) * vol * min(1, i / 200) * (1 - t) ** 1.2)
        return out

    out = {
        # conditions: a dull knock and a minor dyad on; a lifting pair off
        "condition_on": mix(noise("cond", 0.25, 0.35, 0.85), tone(185, 0.35, 0.22), tone(220, 0.35, 0.16)),
        "condition_off": notes([392, 523], 0.12, vol=0.2),
        "condition_on_prone": mix(noise("thud", 0.3, 0.9, 0.92), tone(70, 0.3, 0.45, 0.6)),
        "condition_on_poisoned": mix(noise("bub", 0.4, 0.2, 0.3), tone(160, 0.4, 0.18, 0.7, "square")),
        "condition_on_frightened": wobble(330, 0.6, 0.2, 0.06, 11.0),
        "condition_on_paralyzed": mix(tone(1568, 0.7, 0.1, 1.0), tone(1661, 0.7, 0.08, 1.0), noise("frost", 0.5, 0.12, 0.2)),
        "condition_on_restrained": mix(noise("rope", 0.45, 0.35, 0.95), tone(98, 0.45, 0.2, 1.1, "square")),
        "condition_on_grappled": mix(noise("grip", 0.3, 0.5, 0.9), tone(123, 0.3, 0.25, 0.8, "square")),
        # a cast, then one per school (cast_<school>), most specific first in sound_for()
        "cast": mix(noise("cast", 0.35, 0.2, 0.75), tone(440, 0.35, 0.15, 1.5)),
        "cast_abjuration": mix(notes([659, 988], 0.14, vol=0.16), shimmer("abj", 988, 0.4)),
        "cast_conjuration": seq(noise("conj", 0.18, 0.25, 0.6), tone(784, 0.12, 0.22, 0.8)),
        "cast_divination": shimmer("div", 1319, 0.45, 0.1, 6),
        "cast_enchantment": wobble(523, 0.55, 0.18, 0.025, 6.0),
        "cast_evocation": mix(noise("evo", 0.4, 0.55, 0.55), tone(220, 0.4, 0.25, 0.5)),
        "cast_illusion": mix(tone(587, 0.5, 0.12, 1.06), tone(599, 0.5, 0.12, 0.95), shimmer("ill", 880, 0.4, 0.06)),
        "cast_necromancy": mix(tone(147, 0.6, 0.25, 0.7, "square"), noise("breath", 0.6, 0.15, 0.97)),
        "cast_transmutation": tone(330, 0.5, 0.22, 2.0),
        # concentration broken: a thin glass snap and a falling tone
        "concentration_broken": seq(noise("snapc", 0.04, 0.6, 0.05), tone(1760, 0.3, 0.14, 0.4)),
        # a creature's trick: a low snarl rising
        "trait": mix(tone(110, 0.3, 0.25, 1.4, "square"), noise("snarl", 0.3, 0.25, 0.8)),
        # Heroic Inspiration: gained (a warm rising arpeggio), used (a quick flourish), readied (a soft click)
        "inspired": mix(notes([523, 659, 784, 1047], 0.1, vol=0.22), shimmer("insp", 1047, 0.5, 0.06)),
        "inspiration_used": notes([784, 1047, 1319], 0.06, vol=0.22),
        "inspiration_armed": mix(noise("arm", 0.02, 0.4, 0.4), tone(1175, 0.08, 0.16)),
    }
    # The curated spells (0.8.0 T2): how each leaves the caster and how it lands. launch_<spell>,
    # then <spell>_hit for an attack, <spell>_fail for a save the target failed (sound_for()).
    attacks = {"ray_of_frost": 1319, "shocking_grasp": 880, "magic_missile": 1047, "scorching_ray": 659,
               "guiding_bolt": 988, "inflict_wounds": 147, "ray_of_sickness": 196}
    saves = {"burning_hands": 330, "thunderwave": 98, "shatter": 1568, "fireball": 165, "lightning_bolt": 1175}
    for sp, f in attacks.items():
        out["launch_" + sp] = mix(noise("l" + sp, 0.25, 0.25, 0.6), tone(f, 0.25, 0.14, 1.3))
        out[sp + "_hit"] = mix(noise("h" + sp, 0.2, 0.5, 0.5), tone(f * 0.75, 0.2, 0.2, 0.6))
    for sp, f in saves.items():
        out["launch_" + sp] = mix(noise("l" + sp, 0.3, 0.3, 0.7), tone(f, 0.3, 0.14, 1.6))
        out[sp + "_fail"] = mix(noise("f" + sp, 0.45, 0.7, 0.75), tone(f * 0.5, 0.45, 0.25, 0.5))
    return out


def clatter(seed="dice"):
    """Bone dice tumbling: a handful of short knocks, closer together as they settle."""
    rng, out, at = random.Random(seed), [0.0] * int(0.5 * RATE), 0.0
    for k in range(7):
        knock = mix(noise("knock%d" % k if seed == "dice" else "%s%d" % (seed, k), 0.025, 0.5, 0.35),
                    tone(rng.uniform(1800, 2600), 0.03, 0.18))
        i = int(at * RATE)
        for j, v in enumerate(knock):
            if i + j < len(out):
                out[i + j] += v * (1 - k / 9)
        at += 0.09 * (0.8 ** k) + rng.uniform(0, 0.02)
    return out


def semitone(n):
    return 220.0 * 2 ** (n / 12)


def explore():
    out = []
    for root, third in ((0, 3), (-4, 0), (-2, 2), (-5, -2)):     # slow minor arpeggios
        line = seq(*[tone(semitone(n), 0.5, 0.16) for n in (root, third, root + 7, root + 12) * 2])
        out += mix(line, tone(semitone(root - 12), 4.0, 0.14))
    return out


def combat():
    out = []
    for root in (0, 0, -4, -2):
        for i in range(8):                                       # 8 x 0.2 s per bar
            beat = tone(semitone(root - 12), 0.2, 0.18, shape="square")
            if i % 2 == 0:
                beat = mix(beat, noise("drum%d" % i, 0.2, 0.6, 0.8))
            out += mix(beat, tone(semitone(root + (0, 7, 3, 7)[i % 4]), 0.2, 0.12))
    return out


def ambience(kind, index):
    """An 8 s seamless loop: a drone plus sparse drips, different for every room kind."""
    rng = random.Random(kind)
    secs = 8
    n = secs * RATE
    base = round((48 + index * 5) * secs) / secs    # whole cycles, so the loop has no click
    out = [0.07 * math.sin(2 * math.pi * base * i / RATE)
           + 0.035 * math.sin(2 * math.pi * base * 1.5 * i / RATE)
           * (0.5 + 0.5 * math.sin(2 * math.pi * i / n)) for i in range(n)]
    for _ in range(3 + index % 4):
        drip = tone(rng.uniform(500, 1500), 0.18, 0.07, 1.3)
        at = rng.randrange(0, n - len(drip))
        for i, s in enumerate(drip):
            out[at + i] += s
    return out


def item_sfx():
    """0.11.0 T5: items, coins and the peddler (AudioDirector.item_sounds): a soft pick-up, a
    clink of coins, the peddler's buy and sell, a hum for attunement, a buckle for equipping."""
    def notes(freqs, secs=0.11, shape="sine", vol=0.3):
        return seq(*[tone(f, secs, vol, shape=shape) for f in freqs])

    def clinks(seed, n, vol=0.16):
        rng = random.Random(seed)
        parts = []
        for i in range(n):
            gap = [0.0] * int(rng.uniform(0.02, 0.06) * RATE)
            f = rng.choice([2349, 2637, 2960, 3136, 3520])
            parts.append(gap)
            parts.append(mix(tone(f, 0.07, vol, 0.98), tone(f * 1.5, 0.05, vol * 0.4)))
        return seq(*parts)

    return {
        "item_pickup": mix(noise("cloth", 0.12, 0.25, 0.6), notes([880, 1175], 0.06, vol=0.2)),
        "coins": clinks("coins", 5),
        "coins_2": clinks("coins2", 4),
        "shop_buy": seq(clinks("buy", 3, 0.14), notes([784, 1047], 0.08, vol=0.2)),
        "shop_sell": seq(notes([1047, 784], 0.08, vol=0.2), clinks("sell", 3, 0.14)),
        "attune": mix(tone(220, 0.7, 0.16, 1.02), tone(330, 0.7, 0.1, 1.01), seq([0.0] * int(0.2 * RATE), tone(660, 0.5, 0.08, 1.0))),
        "equip": mix(noise("buckle", 0.09, 0.45, 0.35), tone(330, 0.09, 0.2, 0.8, "square")),
    }


def audio():
    kinds = ["entrance_hall", "chamber", "hall", "shrine", "crypt", "storeroom", "cavern",
             "library", "barracks", "well_room", "kennel"]
    files = {"sfx/" + k: audio_levels.level(v, RATE, k) for k, v in {**sfx(), **spell_sfx(), **item_sfx()}.items()}
    files["music/explore"] = explore()
    files["music/combat"] = combat()
    files["music/defeat"] = seq(*[tone(semitone(n), 0.9, 0.25) for n in (0, -2, -4, -5)],
                                tone(semitone(-12), 2.5, 0.25))
    files.update({"ambience/" + k: ambience(k, i) for i, k in enumerate(kinds)})
    out = {"audio/%s.wav" % k: wav(v) for k, v in files.items()}
    out.update(biome_sounds.ambience_files())   # 0.12.0 T4: a bed per biome (scripts/biome_sounds.py)
    return out


SOUND_EXTS = (".wav", ".ogg")


def sound_taken(target, sounds):
    """A sound file of this name already exists in some format (an .ogg stand-in or the owner's),
    or this is a variant (step_2) of a sound whose first file isn't the generated one: a stand-in
    or the owner's set of variants is not topped up with generated ones."""
    if any(target.with_suffix(e).is_file() for e in SOUND_EXTS):
        return True
    base = audio_levels.base_name(target.stem)
    if base == target.stem:
        return False
    first = target.with_name(base + ".wav")
    gen = sounds.get(first.relative_to(GAME).as_posix())
    return not (first.is_file() and gen is not None and first.read_bytes() == gen)


def refresh_manifest(sounds):
    """Records the generated sounds that are on disk, keeps stand-in entries whose file is
    still there, and marks every other audio file as the owner's (docs/ASSETS.md)."""
    audio_dir = GAME / "audio"
    data = audio_levels.load_manifest()
    data["sources"]["generated"] = {
        "title": "scripts/make-placeholders.py", "author": "Emberdeep (generated stand-ins, to be replaced)",
        "license": "own", "url": ""}
    files = {}
    for p in sorted(audio_dir.rglob("*")):
        if p.suffix not in SOUND_EXTS or not p.is_file():
            continue
        rel = p.relative_to(audio_dir).as_posix()
        old = data["files"].get(rel, {})
        sha = audio_levels.sha256(p)
        gen = sounds.get("audio/" + rel)
        if gen is not None and p.read_bytes() == gen:
            e = {"status": "generated", "source": "generated", "license": "own", "sha256": sha}
            if rel.startswith("sfx/"):
                e["peak_db"], e["loudness_db"] = [round(v, 1) for v in wav_levels(gen)]
            files[rel] = e
        elif old.get("status") == "standin" and old.get("sha256") == sha:
            files[rel] = old
        else:
            files[rel] = {"status": "owner", "source": "owner", "license": "own", "sha256": sha}
    data["sources"].setdefault("owner", {"title": "the owner's own work", "author": "the owner", "license": "own", "url": ""})
    data["files"] = files
    audio_levels.save_manifest(data)
    return data


def wav_levels(data):
    with wave.open(io.BytesIO(data)) as w:
        n = w.getnframes()
        raw = w.readframes(n)
        rate = w.getframerate()
    samples = [v / 32768 for v in struct.unpack("<%dh" % n, raw)]
    return audio_levels.measure(samples, rate)


def stale_standing(files):
    """0.13.0 T5: generated standing stand-ins whose square token the owner has since redrawn
    (the 2.5D view would keep showing the old drawing): their paths under game/."""
    squares = {k: v for k, v in files.items() if k.startswith("art/monsters/") or k.startswith("art/tokens/")}
    for key, im in _creature_tokens().items():
        squares.setdefault("art/monsters/%s.png" % key, im.png())
    out = []
    for path, data in sorted(files.items()):
        if not path.startswith("art/" + STANDING):
            continue
        square = "art/" + path[len("art/" + STANDING):]
        target, sq = GAME / path, GAME / square
        if target.is_file() and target.read_bytes() == data and sq.is_file() and square in squares and sq.read_bytes() != squares[square]:
            out.append(path)
    return out


def main():
    sounds = audio()
    files = {**art(), **sounds}
    if "--list" in sys.argv:
        same = [p for p, data in files.items() if not p.startswith("audio/") and (GAME / p).is_file()
                and (GAME / p).read_bytes() == data]
        art_files = sorted(p.relative_to(GAME).as_posix() for p in (GAME / "art").rglob("*.png"))
        for p in art_files:
            print("%-10s %s" % ("generated" if p in same else "owner", p))
        for p in stale_standing(files):
            print("%-10s %s  (its square token is yours now: draw a tall one or delete this stand-in)" % ("stale", p))
        data = audio_levels.load_manifest()
        audio_dir = GAME / "audio"
        counts = {"generated": len(same), "standin": 0, "owner": len(art_files) - len(same)}
        for p in sorted(audio_dir.rglob("*")):
            if p.suffix in SOUND_EXTS and p.is_file():
                rel = p.relative_to(audio_dir).as_posix()
                st = audio_levels.status_of(data, rel, audio_dir)
                if st == "generated" and p.read_bytes() != sounds.get("audio/" + rel):
                    st = "owner"
                counts[st] = counts.get(st, 0) + 1
                e = data["files"].get(rel, {})
                src = data["sources"].get(e.get("source", ""), {})
                extra = "  (%s, %s)" % (src.get("title", e.get("source", "")), e.get("license", "")) if st == "standin" else ""
                print("%-10s audio/%s%s" % (st, rel, extra))
        print("%d generated (still placeholders), %d stand-ins, %d the owner's" % (
            counts["generated"], counts["standin"], counts["owner"]))
        return
    written = 0
    for path, data in files.items():
        target = GAME / path
        if not target.exists() and not (path.startswith("audio/") and sound_taken(target, sounds)):
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(data)
            written += 1
    refresh_manifest(sounds)
    print("wrote %d placeholder files, kept %d existing; game/audio/STANDINS.json refreshed" % (written, len(files) - written))


if __name__ == "__main__":
    main()
