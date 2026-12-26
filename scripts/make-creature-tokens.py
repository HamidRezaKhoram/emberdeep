#!/usr/bin/env python3
"""Draws the stand-in tokens of the biomes' creatures (ROADMAP 0.12.0 track T5) into
game/art/monsters/<key>.png: original 32x32 pixel shapes in the style of the 0.1.0 set, made
with scripts/make-placeholders.py's own helpers (Img, person, flyer, crawler, blob, eyes), so the
new creatures look like the old ones. Standard library only; the output is the same on every run.

    python3 scripts/make-creature-tokens.py          write the missing tokens (never overwrites)
    python3 scripts/make-creature-tokens.py --list   each token: generated, missing or the owner's
    python3 scripts/make-creature-tokens.py --check  exit 1 when one is missing

A file that's there is never written over: save your own drawing as the key's file name
(docs/ASSETS.md) and it stays. Then import: .tools/godot --headless --path game --import
"""
import importlib.util
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))   # make-placeholders.py imports audio_levels from here
_spec = importlib.util.spec_from_file_location("make_placeholders", HERE / "make-placeholders.py")
mp = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(mp)
Img, rgb, eyes, CLEAR = mp.Img, mp.rgb, mp.eyes, mp.CLEAR
DEST = mp.GAME / "art" / "monsters"


def fungus(cap, spot, stalk, feelers):
    """A tall toadstool seen from the side: a round cap with spots, a pale stalk, feelers."""
    im = Img()
    im.rect(13, 14, 6, 15, rgb(stalk))
    im.rect(11, 27, 10, 3, rgb(stalk))
    im.oval(16, 11, 12, 8, rgb(cap))
    for x, y in ((9, 9), (15, 6), (21, 9), (12, 13), (19, 13)):
        im.rect(x, y, 3, 2, rgb(spot))
    for x0, side in ((10, -1), (22, 1)):   # the feelers that rot what they touch
        for k in range(7):
            im.rect(x0 + side * k, 19 + (k // 2), 1, 2, rgb(feelers))
    im.outline()
    return im


def swarm(body, eye, seed, count, size, wings=False, edge=(150, 140, 160, 255)):
    """Many small bodies scattered over the square: bats, rats, insects."""
    import random
    im = Img()
    rng = random.Random(seed)
    spots = []
    while len(spots) < count:
        x, y = rng.randrange(4, 28), rng.randrange(4, 28)
        if all(abs(x - a) + abs(y - b) >= size + 2 for a, b in spots):
            spots.append((x, y))
    for x, y in spots:
        if wings:
            im.rect(x - size, y, size * 2 + 1, 1, rgb(body))
            im.rect(x - size + 1, y - 1, 2, 1, rgb(body))
            im.rect(x + size - 2, y - 1, 2, 1, rgb(body))
        im.oval(x + 0.5, y + 0.5, size / 2 + 0.6, size / 2, rgb(body))
        im.rect(x, y, 1, 1, rgb(eye))
    im.outline(edge)   # a light edge: a swarm of small dark bodies still reads on a dark floor
    return im


def rust_monster():
    im = Img()
    shell, belly, rust = rgb("b0603a"), rgb("d89060"), rgb("e0a040")
    for x in (7, 12, 18, 23):                  # legs
        im.rect(x, 22, 2, 7, shell)
    im.oval(15, 18, 12, 7, shell)
    for x in range(6, 26, 4):                  # armoured plates
        im.rect(x, 14, 1, 9, belly)
    im.oval(26, 15, 5, 5, shell)
    eyes(im, 25, 28, 13, "ffd94a")
    for k in range(6):                         # the two feathery antennae
        im.rect(27 + k // 3, 9 - k, 1, 1, rust)
        im.rect(24 - k // 3, 9 - k, 1, 1, rust)
    im.outline()
    return im


def specter():
    im = Img()
    body = (190, 205, 230, 200)                # pale and see-through
    im.oval(16, 13, 9, 10, body)
    for x in range(7, 26, 3):                  # a ragged hem
        im.rect(x, 20, 2, 9 - (x % 4), body)
    im.rect(4, 14, 4, 2, body)                 # reaching arms
    im.rect(24, 14, 4, 2, body)
    eyes(im, 12, 18, 11, "202040")
    im.rect(14, 16, 4, 2, rgb("202040"))       # a mouth that wails
    im.outline((70, 80, 120, 255))
    return im


def crab(shell, claw, eye):
    im = Img()
    for side in (-1, 1):
        for k in range(3):                     # legs
            im.rect(16 + 9 + k if side > 0 else 16 - 13 - k, 18 + k * 3, 4, 1, rgb(shell))
    im.oval(16, 19, 10, 7, rgb(shell))
    im.oval(6, 9, 4.5, 4, rgb(claw))           # big claws
    im.oval(26, 9, 4.5, 4, rgb(claw))
    im.rect(5, 8, 3, 2, CLEAR)
    im.rect(25, 8, 3, 2, CLEAR)
    im.rect(8, 12, 2, 5, rgb(shell))
    im.rect(22, 12, 2, 5, rgb(shell))
    eyes(im, 12, 18, 13, eye)
    im.outline()
    return im


def sahuagin():
    im = mp.person("3a7a6a", "2a4a50", "ffd94a")
    im.rect(14, 1, 4, 4, rgb("2a5a50"))        # a fin on the head
    im.rect(4, 20, 3, 3, rgb("e6e0cc"))        # claws
    im.rect(25, 20, 3, 3, rgb("e6e0cc"))
    im.rect(13, 13, 6, 1, rgb("e6e0cc"))       # needle teeth
    im.outline()
    return im


def mephit(body, wing, eye, wisp, wisps):
    """A small winged imp with wisps of its element (ice or steam) about it."""
    im = Img()
    im.oval(16, 16, 12, 4, rgb(wing))          # bat wings
    im.oval(16, 18, 5, 7, rgb(body))
    im.oval(16, 10, 5, 5, rgb(body))
    im.rect(12, 4, 2, 3, rgb(body))            # little horns
    im.rect(18, 4, 2, 3, rgb(body))
    eyes(im, 13, 17, 9, eye)
    for x, y in wisps:
        im.rect(x, y, 2, 2, rgb(wisp))
    im.outline()
    return im


def tokens():
    return {
        "violet_fungus": fungus("8a4ab0", "d0a8f0", "e0d8c8", "b070d0"),
        "swarm_of_bats": swarm("6a5658", "ff5040", 41, 7, 3, wings=True),
        "swarm_of_rats": swarm("9b7f72", "ff5040", 7, 8, 4),
        "swarm_of_insects": swarm("8a9a3a", "f0f070", 13, 16, 2),
        "rust_monster": rust_monster(),
        "specter": specter(),
        "giant_crab": crab("b04a30", "d06a40", "201418"),
        "sahuagin": sahuagin(),
        "ice_mephit": mephit("a8d8f0", "7ab0d0", "203050", "f4f8ff", ((4, 6), (27, 5), (6, 26), (25, 27))),
        "steam_mephit": mephit("c0b0a8", "908078", "ff6030", "e8e8e8", ((5, 4), (26, 3), (3, 24), (27, 25))),
    }


def main():
    args = sys.argv[1:]
    DEST.mkdir(parents=True, exist_ok=True)
    missing = 0
    for key, im in tokens().items():
        path = DEST / (key + ".png")
        data = im.png()
        if "--list" in args:
            state = "missing" if not path.exists() else ("generated" if path.read_bytes() == data else "the owner's")
            print("%-20s %s" % (key, state))
        elif "--check" in args:
            if not path.exists():
                print("missing: %s" % path)
                missing += 1
        elif not path.exists():
            path.write_bytes(data)
            print("wrote %s" % path.relative_to(mp.GAME.parent))
    sys.exit(1 if missing else 0)


if __name__ == "__main__":
    main()
