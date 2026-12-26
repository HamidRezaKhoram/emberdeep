#!/usr/bin/env python3
"""Recolours one grey stand-in tile set into every biome's palette (0.12.0, "The deep changes"):
Dead Cells' trick of a gradient map. Each pixel's lightness (CIE L*) is looked up on a gradient
through the biome's own colours, so one stand-in set gives every biome its hue until the owner
paints each one (docs/ASSETS.md, "Biome looks"; DESIGN_NOTES 9.6).

    scripts/recolour-biome.py                 write art/regions/<biome>/tiles/ for every biome
                                              from game/art/tiles/ (only files that are missing)
    scripts/recolour-biome.py overgrown mines only those biomes
    scripts/recolour-biome.py --force         also rewrite region tiles that are still generated
                                              (byte for byte what this script or
                                              make-placeholders.py wrote); never the owner's
    scripts/recolour-biome.py --check         the floors' mean CIEDE2000 between the biomes of
                                              each world and their luminance; exit 1 if a pair
                                              is under 15 or a floor over 0.04

The gradient (lightness of the source -> colour): 0 -> the floor's shadow, the source floors'
mean -> palette.floor, the source walls' mean -> palette.wall, as far again -> palette.accent,
100 -> the accent lightened. It runs in CIE Lab, so the steps between stops are even to the eye.
Pixels with a colour of their own (a door's wood, its gold handle, a trap's red cross) keep it:
only grey-ish pixels (HSV saturation under 0.3) are mapped, as HeroLooks keeps a layer's colours.

Palettes: the biome data itself, one source of truth with the game (Biomes.info / BiomeLook):
game/data/rules/biomes.json `biomes.<id>.palette` for the shared five and each world file's
`biomes.<id>.rules.palette` (game/data/settings/*.json) for its own; `dressing` beside them. The colour maths (sRGB <-> Lab, CIEDE2000) is the standard
library's; Pillow is used only to read and write files from the command line, so
make-placeholders.py can import this module and stay standard-library only.
"""
import colorsys
import hashlib
import itertools
import json
import math
import sys
from pathlib import Path

GAME = Path(__file__).resolve().parent.parent / "game"
SETTINGS = GAME / "data" / "settings"
BIOMES_JSON = GAME / "data" / "rules" / "biomes.json"
GENERATED = GAME / "data" / "dev" / "generated.json"
# The tile names the map draws (MapView.TILE_NAMES) plus the wall sheet and the variants.
TILES = ["floor", "floor_2", "floor_3", "wall", "wall_2", "wall_autotile", "door_closed", "door_open",
         "rubble", "door_locked", "door_trapped", "door_secret", "stairs_down"]
# 0.13.0 T5: the 2.5D faces (32x48), recoloured the same way; their normal maps (_n) never are.
FACES = ["wall_face", "wall_face_2", "door_closed_face", "door_open_face", "door_locked_face", "door_trapped_face",
         "door_secret_face", "stairs_down_face", "rubble_face"]
# 0.12.0 biome contract: the shared five, then each world's own three.
WORLDS = {
    "classic": ["cellars", "overgrown", "mines", "crypt", "fungal_deep"],
    "hollow_hill": ["root_hollows", "barrows", "under_court"],
    "merehall": ["howes", "sea_caves", "drowned_hall"],
    "saltmill": ["ice_graves", "black_river", "mill_deeps"],
    "spindlefell": ["old_workings", "warrens", "sump"],
}
# a world's level 4 is overgrown or mines (the seed's choice), its level 5 on fungal_deep
WORLD_SHARED = ["overgrown", "mines", "fungal_deep"]
SATURATED = 0.3     # HSV saturation at or above which a pixel keeps its own colour
MIN_DE = 15.0       # ROADMAP 0.12.0: two biomes of one world differ by this much (mean CIEDE2000)
MAX_FLOOR_LUM = 0.04   # tokens and numbers keep 3:1 over floors this dark (tests/test_biome_look.gd)


# --- colour --------------------------------------------------------------------------------

def _lin(v):
    v /= 255.0
    return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4


def _unlin(v):
    v = min(1.0, max(0.0, v))
    return 255.0 * (12.92 * v if v <= 0.0031308 else 1.055 * v ** (1 / 2.4) - 0.055)


def hex_rgb(h):
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16))


def luminance(c):
    """WCAG 2 relative luminance of an sRGB (0-255) colour."""
    r, g, b = (_lin(x) for x in c[:3])
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def to_lab(c):
    r, g, b = (_lin(x) for x in c[:3])
    x = (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047
    y = 0.2126 * r + 0.7152 * g + 0.0722 * b
    z = (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883
    f = lambda t: t ** (1 / 3) if t > 0.008856 else 7.787 * t + 16 / 116
    return (116 * f(y) - 16, 500 * (f(x) - f(y)), 200 * (f(y) - f(z)))


def from_lab(lab):
    L, a, b = lab
    fy = (L + 16) / 116
    fx, fz = fy + a / 500, fy - b / 200
    fi = lambda t: t ** 3 if t ** 3 > 0.008856 else (t - 16 / 116) / 7.787
    x, y, z = fi(fx) * 0.95047, fi(fy), fi(fz) * 1.08883
    r = 3.2406 * x - 1.5372 * y - 0.4986 * z
    g = -0.9689 * x + 1.8758 * y + 0.0415 * z
    bb = 0.0557 * x - 0.2040 * y + 1.0570 * z
    return tuple(int(round(_unlin(v))) for v in (r, g, bb))


def ciede2000(l1, l2):
    """CIEDE2000 colour difference of two Lab colours (Sharma, Wu and Dalal 2005)."""
    L1, a1, b1 = l1
    L2, a2, b2 = l2
    c1, c2 = math.hypot(a1, b1), math.hypot(a2, b2)
    cb = (c1 + c2) / 2
    g = 0.5 * (1 - math.sqrt(cb ** 7 / (cb ** 7 + 25 ** 7)))
    a1p, a2p = (1 + g) * a1, (1 + g) * a2
    c1p, c2p = math.hypot(a1p, b1), math.hypot(a2p, b2)
    h1p = math.degrees(math.atan2(b1, a1p)) % 360
    h2p = math.degrees(math.atan2(b2, a2p)) % 360
    dl, dc = L2 - L1, c2p - c1p
    if c1p * c2p == 0:
        dh = 0.0
    else:
        dh = h2p - h1p
        if dh > 180:
            dh -= 360
        elif dh < -180:
            dh += 360
    dH = 2 * math.sqrt(c1p * c2p) * math.sin(math.radians(dh / 2))
    lb, cbp = (L1 + L2) / 2, (c1p + c2p) / 2
    if c1p * c2p == 0:
        hb = h1p + h2p
    elif abs(h1p - h2p) <= 180:
        hb = (h1p + h2p) / 2
    else:
        hb = (h1p + h2p + 360) / 2 if h1p + h2p < 360 else (h1p + h2p - 360) / 2
    t = (1 - 0.17 * math.cos(math.radians(hb - 30)) + 0.24 * math.cos(math.radians(2 * hb))
         + 0.32 * math.cos(math.radians(3 * hb + 6)) - 0.20 * math.cos(math.radians(4 * hb - 63)))
    dth = 30 * math.exp(-((hb - 275) / 25) ** 2)
    rc = 2 * math.sqrt(cbp ** 7 / (cbp ** 7 + 25 ** 7))
    sl = 1 + 0.015 * (lb - 50) ** 2 / math.sqrt(20 + (lb - 50) ** 2)
    sc, sh = 1 + 0.045 * cbp, 1 + 0.015 * cbp * t
    rt = -math.sin(math.radians(2 * dth)) * rc
    return math.sqrt((dl / sl) ** 2 + (dc / sc) ** 2 + (dH / sh) ** 2 + rt * (dc / sc) * (dH / sh))


def _mix(a, b, k):
    return tuple(a[i] + (b[i] - a[i]) * k for i in range(3))


# --- palettes ------------------------------------------------------------------------------

def palettes():
    """{biome id: {"palette": {floor, wall, accent, torch, remembered}, "dressing": [...]}} with
    hex colours without the '#': biomes.json's shared biomes, then each world file's own (its
    `rules`); a world's tuning of a shared biome (no `level`) changes only that world, so it is
    not read here."""
    out = {}

    def take(bid, e):
        if isinstance(e, dict) and isinstance(e.get("palette"), dict):
            out[bid] = {"palette": {k: str(v).lstrip("#") for k, v in e["palette"].items()},
                        "dressing": list(e.get("dressing", []))}

    for bid, e in json.loads(BIOMES_JSON.read_text()).get("biomes", {}).items():
        take(bid, e)
    for f in sorted(SETTINGS.glob("*.json")):
        for bid, e in json.loads(f.read_text()).get("biomes", {}).items():
            rules = e.get("rules", {}) if isinstance(e, dict) else {}
            if "level" in rules:
                take(bid, rules)
    return out


def all_biomes():
    seen = []
    for ids in WORLDS.values():
        for b in ids:
            if b not in seen:
                seen.append(b)
    return seen


def world_sets():
    """{world: [its biome ids]} as a delve there can reach them: classic's five; a world's own
    three, then overgrown or mines, then fungal_deep."""
    out = {"classic": WORLDS["classic"]}
    for w, ids in WORLDS.items():
        if w != "classic":
            out[w] = ids + WORLD_SHARED
    return out


# --- the gradient map --------------------------------------------------------------------------

def anchors(source):
    """Lightness (L*) of the source set's floors and walls: where the palette's stops sit."""
    def mean_l(names):
        ls = [to_lab(p)[0] for n in names if n in source for row in source[n] for p in row if p[3] > 0]
        return sum(ls) / len(ls)
    floor_l = mean_l(["floor", "floor_2", "floor_3"])
    wall_l = mean_l(["wall", "wall_2"])
    return floor_l, max(wall_l, floor_l + 4.0)


def gradient(palette, floor_l, wall_l):
    """[(L* of the source, Lab colour)] stops, lightest last."""
    floor = to_lab(hex_rgb(palette["floor"]))
    wall = to_lab(hex_rgb(palette["wall"]))
    accent = to_lab(hex_rgb(palette["accent"]))
    shadow = (floor[0] * 0.4, floor[1] * 0.6, floor[2] * 0.6)
    top = _mix(accent, (100.0, 0.0, 0.0), 0.5)
    hi = min(95.0, wall_l + (wall_l - floor_l))
    edge = _mix(wall, accent, 0.65)   # a wall's lit edge leans to the accent, not all the way
    return [(0.0, shadow), (floor_l, floor), (wall_l, wall), (hi, edge), (100.0, top)]


def _lookup(stops, l):
    if l <= stops[0][0]:
        return stops[0][1]
    for (l0, c0), (l1, c1) in zip(stops, stops[1:]):
        if l <= l1:
            return _mix(c0, c1, (l - l0) / max(1e-6, l1 - l0))
    return stops[-1][1]


def keeps_colour(p):
    return colorsys.rgb_to_hsv(p[0] / 255.0, p[1] / 255.0, p[2] / 255.0)[1] >= SATURATED


def recolour(pixels, stops):
    """A copy of `pixels` (rows of RGBA tuples) through the gradient."""
    cache = {}
    out = []
    for row in pixels:
        new = []
        for p in row:
            if p[3] == 0 or keeps_colour(p):
                new.append(p)
                continue
            key = p[:3]
            if key not in cache:
                cache[key] = from_lab(_lookup(stops, to_lab(p)[0]))
            new.append(cache[key] + (p[3],))
        out.append(new)
    return out


def recolour_set(source, palette):
    """{tile name: pixels} -> the same names in the biome's colours."""
    floor_l, wall_l = anchors(source)
    stops = gradient(palette, floor_l, wall_l)
    return {name: recolour(px, stops) for name, px in source.items()}


def mean_de(a, b):
    """Mean CIEDE2000 over the opaque pixels two same-sized pictures share."""
    total, n = 0.0, 0
    cache = {}
    for ra, rb in zip(a, b):
        for pa, pb in zip(ra, rb):
            if pa[3] == 0 or pb[3] == 0:
                continue
            key = (pa[:3], pb[:3])
            if key not in cache:
                cache[key] = ciede2000(to_lab(pa), to_lab(pb))
            total += cache[key]
            n += 1
    return total / max(1, n)


def mean_luminance(px):
    ls = [luminance(p) for row in px for p in row if p[3] > 0]
    return sum(ls) / max(1, len(ls))


# --- files (Pillow, command line only) ------------------------------------------------------------

def _read(path):
    from PIL import Image
    im = Image.open(path).convert("RGBA")
    w, h = im.size
    data = list(im.getdata()) if not hasattr(im, "get_flattened_data") else list(im.get_flattened_data())
    return [data[y * w:(y + 1) * w] for y in range(h)]


def png(px):
    """PNG bytes of RGBA rows, written exactly as make-placeholders.py's Img.png() writes them
    (so generated.json's hashes hold whichever script wrote a tile)."""
    import struct
    import zlib

    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data))
    raw = b"".join(b"\0" + bytes(v for p in row for v in p) for row in px)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", len(px[0]), len(px), 8, 6, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


def _generated_hashes():
    if GENERATED.is_file():
        return set(json.loads(GENERATED.read_text()).get("files", {}).values())
    return set()


def check(sets=None):
    """Prints each world's floor pairs and the floors' luminance; True if all pass."""
    pal = palettes()
    source = {n: _read(GAME / "art" / "tiles" / (n + ".png")) for n in ("floor", "wall", "wall_2", "floor_2", "floor_3")}
    floors = {}
    for b in all_biomes():
        path = GAME / "art" / "regions" / b / "tiles" / "floor.png"
        floors[b] = _read(path) if path.is_file() else recolour_set(source, pal[b]["palette"])["floor"]
    ok = True
    for w, ids in (sets or world_sets()).items():
        pairs = sorted((mean_de(floors[a], floors[b]), a, b) for a, b in itertools.combinations(ids, 2))
        low = pairs[0]
        ok = ok and low[0] >= MIN_DE
        print("%-12s lowest pair %-26s %5.1f   (pairs %d)" % (w, low[1] + "/" + low[2], low[0], len(pairs)))
    for b in all_biomes():
        lum = mean_luminance(floors[b])
        ok = ok and lum <= MAX_FLOOR_LUM
        print("  %-13s floor luminance %.3f%s" % (b, lum, "" if lum <= MAX_FLOOR_LUM else "  TOO LIGHT"))
    return ok


def main(argv):
    if "--check" in argv:
        sys.exit(0 if check() else 1)
    force = "--force" in argv
    wanted = [a for a in argv if not a.startswith("--")] or all_biomes()
    pal = palettes()
    missing = [b for b in wanted if b not in pal]
    if missing:
        sys.exit("no palette for %s (game/data/rules/biomes.json, game/data/settings/*.json biomes)" % ", ".join(missing))
    source = {}
    for n in TILES + FACES:
        p = GAME / "art" / "tiles" / (n + ".png")
        if p.is_file():
            source[n] = _read(p)
    generated = _generated_hashes()
    written = kept = 0
    for b in wanted:
        out = recolour_set(source, pal[b]["palette"])
        folder = GAME / "art" / "regions" / b / "tiles"
        folder.mkdir(parents=True, exist_ok=True)
        for n, px in out.items():
            target = folder / (n + ".png")
            if target.exists() and not (force and hashlib.sha256(target.read_bytes()).hexdigest() in generated):
                kept += 1
                continue
            target.write_bytes(png(px))
            written += 1
    print("recoloured %d biome(s): wrote %d tiles, kept %d existing" % (len(wanted), written, kept))


if __name__ == "__main__":
    main(sys.argv[1:])
