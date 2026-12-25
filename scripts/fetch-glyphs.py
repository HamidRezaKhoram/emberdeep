#!/usr/bin/env python3
"""Fetch the button pictures Emberdeep uses from Kenney's Input Prompts (CC0) into
game/art/ui/glyphs/<family>/<name>.png, the names Glyphs (game/scripts/ui/glyphs.gd) looks for.

Only the pictures the game shows are copied (the default bindings of every action, the
rebinding screen's legend and the move pictures), for the keyboard, Xbox, PlayStation, Nintendo
Switch and Steam Deck, so the repository stays small. Every file is checked to be a PNG of a sane
size, and a manifest (game/art/ui/glyphs/SOURCES.json) records where each came from, its
licence and its SHA-256. Pictures that can't be found in the pack are listed, and the game keeps
drawing its own stand-in for them.

    python3 -I scripts/fetch-glyphs.py                    # download the pack from kenney.nl
    python3 -I scripts/fetch-glyphs.py --zip PATH.zip     # a pack you downloaded yourself
    python3 -I scripts/fetch-glyphs.py --sha256 HEX       # refuse a pack that isn't this one
    python3 -I scripts/fetch-glyphs.py --list             # what would be copied, and from where

Then import them: .tools/godot --headless --path game --import

The pack is downloaded into a new, empty temporary directory and only read as a zip: nothing in
it is run, and no path inside it decides where a file is written (our own names do).
Licence: Kenney's Input Prompts are CC0 1.0 (public domain); credit is optional, and we give it
in CREDITS.md and data/credits.json. See docs/ASSETS.md and docs/LEGAL.md.
"""
import argparse
import hashlib
import json
import os
import re
import shutil
import struct
import sys
import tempfile
import urllib.request
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEST = os.path.join(ROOT, "game", "art", "ui", "glyphs")
BINDINGS = os.path.join(ROOT, "game", "data", "input", "bindings.json")
PAGE = "https://kenney.nl/assets/input-prompts"
LICENSE = "CC0 1.0 Universal (public domain dedication), as stated on https://kenney.nl/assets/input-prompts and https://kenney.nl/support"
MAX_BYTES = 64 * 1024        # one prompt picture is a few KB
MAX_TOTAL = 1024 * 1024      # the whole set stays under 1 MB

# Our name -> words that name the same button in Kenney's file names, per family. Kenney's pack
# names files like "xbox_button_a.png", "playstation_button_cross.png", "switch_button_zl.png",
# "keyboard_space.png"; the search below matches these words, so a renamed file in a newer pack
# version is still found as long as its words are.
PAD_WORDS = {
    "xbox": {"a": ["button", "a"], "b": ["button", "b"], "x": ["button", "x"], "y": ["button", "y"],
             "back": ["view"], "start": ["menu"], "lb": ["lb"], "rb": ["rb"], "lt": ["lt"], "rt": ["rt"]},
    "playstation": {"a": ["cross"], "b": ["circle"], "x": ["square"], "y": ["triangle"],
                    "back": ["create"], "start": ["options"], "lb": ["l1"], "rb": ["r1"], "lt": ["l2"], "rt": ["r2"]},
    "switch": {"a": ["button", "b"], "b": ["button", "a"], "x": ["button", "y"], "y": ["button", "x"],
               "back": ["minus"], "start": ["plus"], "lb": ["l"], "rb": ["r"], "lt": ["zl"], "rt": ["zr"]},
    "steamdeck": {"a": ["button", "a"], "b": ["button", "b"], "x": ["button", "x"], "y": ["button", "y"],
                  "back": ["view"], "start": ["menu"], "lb": ["l1"], "rb": ["r1"], "lt": ["l2"], "rt": ["r2"]},
}
COMMON_PAD = {
    "dpad": ["dpad"], "dpad_up": ["dpad", "up"], "dpad_down": ["dpad", "down"], "dpad_left": ["dpad", "left"], "dpad_right": ["dpad", "right"],
    "lstick": ["stick", "l"], "rstick": ["stick", "r"],
    "lstick_up": ["stick", "l", "up"], "lstick_down": ["stick", "l", "down"], "lstick_left": ["stick", "l", "left"], "lstick_right": ["stick", "l", "right"],
    "rstick_up": ["stick", "r", "up"], "rstick_down": ["stick", "r", "down"], "rstick_left": ["stick", "r", "left"], "rstick_right": ["stick", "r", "right"],
    "lstick_click": ["stick", "l", "press"], "rstick_click": ["stick", "r", "press"],
}
FAMILY_WORDS = {"keyboard": "keyboard", "xbox": "xbox", "playstation": "playstation", "switch": "switch", "steamdeck": "steamdeck"}
KEY_WORDS = {"escape": ["escape"], "enter": ["enter"], "kp_enter": ["enter"], "space": ["space"], "tab": ["tab"],
             "backspace": ["backspace"], "delete": ["delete"], "up": ["arrow", "up"], "down": ["arrow", "down"],
             "left": ["arrow", "left"], "right": ["arrow", "right"]}
LEGEND = ["key:Enter", "key:Delete", "key:Escape", "key:Backspace", "joy_button:a", "joy_button:b", "joy_button:x", "joy_button:y"]


def wanted():
    """[(family, our name)] for every picture the game shows."""
    with open(BINDINGS, encoding="utf-8") as f:
        actions = json.load(f)["actions"]
    binds = set(LEGEND) | {"joy_button:dpad", "joy_axis:left_stick"}
    for spec in actions.values():
        if not spec.get("debug"):
            binds.update(b.strip() for b in spec.get("bind", []))
    out = set()
    for b in binds:
        kind, _, value = b.partition(":")
        if kind == "key":
            out.add(("keyboard", "key_" + value.lower().replace(" ", "_")))
            continue
        for fam in PAD_WORDS:
            out.add((fam, pad_name(kind, value)))
    return sorted(out)


def pad_name(kind, value):
    if kind == "joy_button":
        return {"left_shoulder": "lb", "right_shoulder": "rb", "left_stick": "lstick_click", "right_stick": "rstick_click"}.get(value, value)
    if value.startswith("left_trigger"):
        return "lt"
    if value.startswith("right_trigger"):
        return "rt"
    if value.endswith("_stick"):
        return "lstick" if value.startswith("left") else "rstick"
    way = {"x-": "left", "x+": "right", "y-": "up", "y+": "down"}[value[-2:]]
    return ("lstick_" if value.startswith("left") else "rstick_") + way


def words_for(family, name):
    if family == "keyboard":
        key = name[len("key_"):]
        return KEY_WORDS.get(key, [key])
    return PAD_WORDS[family].get(name) or COMMON_PAD.get(name)


def tokens(path):
    return [t for t in re.split(r"[^a-z0-9]+", path.lower()) if t]


def find(entries, family, name):
    """The best PNG in the pack for this family's button: its file name holds the family's word and
    every word of the button, and as few other words as possible; the plain (Default) style first."""
    want = words_for(family, name)
    if not want:
        return None
    best = None
    for e in entries:
        low = e.lower()
        if not low.endswith(".png") or "vector" in low or "double" in low or "outline" in low or "__macosx" in low:
            continue
        base = tokens(os.path.basename(low))[:-1]   # without "png"
        if FAMILY_WORDS[family] not in tokens(low):
            continue
        rest = [t for t in base if t != FAMILY_WORDS[family]]
        if any(w not in rest for w in want):
            continue
        extra = len([t for t in rest if t not in want])
        score = (extra, 0 if "default" in tokens(low) else 1, len(low))
        if best is None or score < best[0]:
            best = (score, e)
    return best[1] if best else None


def png_size(data):
    if data[:8] != b"\x89PNG\r\n\x1a\n" or data[12:16] != b"IHDR":
        return None
    return struct.unpack(">II", data[16:24])


def download(url, into):
    req = urllib.request.Request(url, headers={"User-Agent": "emberdeep-fetch-glyphs"})
    with urllib.request.urlopen(req, timeout=60) as r:
        body = r.read()
    if url.endswith(".zip"):
        path = os.path.join(into, "input-prompts.zip")
        with open(path, "wb") as f:
            f.write(body)
        return path
    links = re.findall(rb'href="([^"]+\.zip)"', body)
    if not links:
        sys.exit("No .zip link on %s: download the pack by hand and pass --zip" % url)
    link = links[0].decode()
    if link.startswith("/"):
        link = "https://kenney.nl" + link
    if not link.startswith("https://kenney.nl/"):
        sys.exit("The download link is not on kenney.nl (%s): refusing" % link)
    return download(link, into)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--zip", help="a Kenney Input Prompts zip you downloaded")
    ap.add_argument("--url", default=PAGE, help="the asset page (or a .zip URL) on kenney.nl")
    ap.add_argument("--sha256", help="the pack's expected SHA-256")
    ap.add_argument("--list", action="store_true", help="only say what would be copied")
    args = ap.parse_args()
    tmp = tempfile.mkdtemp(prefix="emberdeep-glyphs-")   # a new, empty directory for the download
    try:
        path = args.zip or download(args.url, tmp)
        with open(path, "rb") as f:
            digest = hashlib.sha256(f.read()).hexdigest()
        print("pack: %s\nsha256: %s" % (path, digest))
        if args.sha256 and args.sha256.lower() != digest:
            sys.exit("SHA-256 mismatch: expected %s" % args.sha256)
        if not zipfile.is_zipfile(path):
            sys.exit("%s is not a zip file" % path)
        with zipfile.ZipFile(path) as z:
            entries = z.namelist()
            plan, missing = [], []
            for family, name in wanted():
                src = find(entries, family, name)
                (plan if src else missing).append((family, name, src))
            for family, name, src in plan:
                print("%-12s %-16s <- %s" % (family, name, src))
            for family, name, _ in missing:
                print("%-12s %-16s    not in the pack: the game draws its own" % (family, name))
            if args.list:
                return
            manifest, total = {}, 0
            for family, name, src in plan:
                data = z.read(src)
                size = png_size(data)
                if size is None or len(data) > MAX_BYTES or not (8 <= size[0] <= 512 and 8 <= size[1] <= 512):
                    print("skipped %s: not a small PNG" % src)
                    continue
                total += len(data)
                if total > MAX_TOTAL:
                    sys.exit("the set would pass 1 MB: stopping")
                out_dir = os.path.join(DEST, family)
                os.makedirs(out_dir, exist_ok=True)
                with open(os.path.join(out_dir, name + ".png"), "wb") as f:
                    f.write(data)
                manifest["%s/%s.png" % (family, name)] = {"source": "Kenney, Input Prompts: " + src,
                    "license": LICENSE, "sha256": hashlib.sha256(data).hexdigest(), "size": list(size)}
            with open(os.path.join(DEST, "SOURCES.json"), "w", encoding="utf-8") as f:
                json.dump({"pack": os.path.basename(path), "pack_sha256": digest, "author": "Kenney (www.kenney.nl)",
                           "license": LICENSE, "files": manifest}, f, indent=1, sort_keys=True)
            print("wrote %d pictures (%d KB) and SOURCES.json to %s; %d drawn by the game" % (len(manifest), total // 1024, DEST, len(missing)))
            print("now run: .tools/godot --headless --path game --import")
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    main()
