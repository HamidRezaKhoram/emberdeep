#!/usr/bin/env python3
"""Fetch the status icons for conditions from game-icons.net (CC BY 3.0) into
game/art/ui/status/<icon>.png, the names StatusIcons (game/scripts/ui/status_icons.gd) looks
for (data/rules/conditions.json `icon`). Until this runs, the game uses the stand-ins
scripts/make-placeholders.py drew (and StatusIcons draws its own when a file is missing).

game-icons.net's icons are CC BY 3.0: each icon's AUTHOR must be credited ("Icons made by
{author}. Available on https://game-icons.net"). The manifest game/art/ui/status/SOURCES.json
records the author, the icon's name, the licence and the SHA-256 of every file copied, and this
script prints the credit lines for CREDITS.md and data/credits.json (docs/ASSETS.md, docs/LEGAL.md).

    python3 -I scripts/fetch-status-icons.py --zip PATH.zip    # the PNG pack you downloaded
    python3 -I scripts/fetch-status-icons.py                   # download the PNG pack from game-icons.net
    python3 -I scripts/fetch-status-icons.py --sha256 HEX      # refuse a pack that isn't this one
    python3 -I scripts/fetch-status-icons.py --list            # what would be copied, and from where
    python3 -I scripts/fetch-status-icons.py --self-test       # offline check of the matching

The pack: game-icons.net > Download > "PNG" (white icons on a transparent background); its zip
holds <author>/<icon-name>.png (the folder layout may hold a colour/size level first; the search
below only reads the last two parts of each path). The pack is read as a zip in a new, empty
temporary directory: nothing in it is run, and no path inside it decides where a file is written
(our own names do). Then import: .tools/godot --headless --path game --import

The candidates below are icon names on game-icons.net that fit each condition, best first. They
were chosen without browsing the site (this environment can't reach it): --list says which are in
your pack; edit CANDIDATES to pick others (the owner picks the style, ROADMAP 0.8.0 "Needs the owner").
"""
import argparse
import hashlib
import json
import os
import shutil
import struct
import sys
import tempfile
import urllib.request
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEST = os.path.join(ROOT, "game", "art", "ui", "status")
CONDITIONS = os.path.join(ROOT, "game", "data", "rules", "conditions.json")
PACK_URL = "https://game-icons.net/archives/png/zip/ffffff/transparent/game-icons.net.png.zip"
LICENSE = "CC BY 3.0 (https://creativecommons.org/licenses/by/3.0/), as stated on https://game-icons.net/about.html"
MAX_BYTES = 256 * 1024      # one icon PNG
MAX_TOTAL = 3 * 1024 * 1024

# condition id -> [(author, icon name)], best first
CANDIDATES = {
    "blinded": [("lorc", "blindfold"), ("delapouite", "blindfold"), ("lorc", "sight-disabled")],
    "frightened": [("lorc", "terror"), ("lorc", "screaming"), ("delapouite", "scared")],
    "grappled": [("lorc", "grab"), ("delapouite", "grab"), ("lorc", "hand")],
    "incapacitated": [("lorc", "knocked-out-stars"), ("delapouite", "knockout"), ("lorc", "dizzy")],
    "invisible": [("lorc", "invisible"), ("delapouite", "invisible"), ("lorc", "ghost")],
    "paralyzed": [("lorc", "frozen-body"), ("delapouite", "frozen-body"), ("lorc", "lightning-helix")],
    "poisoned": [("lorc", "poison-bottle"), ("sbed", "poison"), ("lorc", "drop")],
    "prone": [("delapouite", "falling"), ("lorc", "falling"), ("delapouite", "person-in-bed")],
    "restrained": [("lorc", "manacles"), ("delapouite", "manacles"), ("lorc", "chain")],
    "unconscious": [("lorc", "sleepy"), ("delapouite", "sleepy"), ("lorc", "night-sleep")],
}


def wanted():
    """[(condition id, icon file stem)] from conditions.json."""
    with open(CONDITIONS, encoding="utf-8") as f:
        data = json.load(f)["conditions"]
    return [(cid, spec.get("icon", cid)) for cid, spec in data.items()]


def find(entries, cid):
    """The first candidate (author, name) the pack has, as (zip entry, author, name), or None."""
    by_tail = {}
    for e in entries:
        parts = e.lower().replace("\\", "/").split("/")
        if len(parts) >= 2 and parts[-1].endswith(".png") and "__macosx" not in parts:
            by_tail.setdefault((parts[-2], parts[-1][:-4]), e)
    for author, name in CANDIDATES.get(cid, []):
        if (author, name) in by_tail:
            return by_tail[(author, name)], author, name
    return None


def png_size(data):
    if data[:8] != b"\x89PNG\r\n\x1a\n" or data[12:16] != b"IHDR":
        return None
    return struct.unpack(">II", data[16:24])


def download(url, into):
    if not url.startswith("https://game-icons.net/"):
        sys.exit("refusing a download that isn't on game-icons.net: %s" % url)
    req = urllib.request.Request(url, headers={"User-Agent": "emberdeep-fetch-status-icons"})
    with urllib.request.urlopen(req, timeout=120) as r:
        body = r.read()
    path = os.path.join(into, "game-icons.png.zip")
    with open(path, "wb") as f:
        f.write(body)
    return path


def credit_lines(manifest):
    authors = sorted({m["author"] for m in manifest.values()})
    return ["Icons made by %s. Available on https://game-icons.net (CC BY 3.0)" % a for a in authors]


def self_test():
    entries = ["icons/ffffff/transparent/1x1/lorc/blindfold.png", "icons/ffffff/transparent/1x1/delapouite/grab.png",
               "__MACOSX/lorc/terror.png", "lorc/terror.png"]
    assert find(entries, "blinded")[1:] == ("lorc", "blindfold")
    assert find(entries, "grappled")[1:] == ("delapouite", "grab")
    assert find(entries, "frightened")[0] == "lorc/terror.png"
    assert find(entries, "prone") is None
    assert set(c for c, _ in wanted()) == set(CANDIDATES), "every condition has candidates"
    assert png_size(b"\x89PNG\r\n\x1a\n" + b"\0\0\0\rIHDR" + struct.pack(">II", 64, 64)) == (64, 64)
    print("self-test: ok")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--zip", help="game-icons.net's PNG pack, downloaded by hand")
    ap.add_argument("--url", default=PACK_URL, help="the pack's URL on game-icons.net")
    ap.add_argument("--sha256", help="the pack's expected SHA-256")
    ap.add_argument("--list", action="store_true", help="only say what would be copied")
    ap.add_argument("--self-test", action="store_true", help="check the matching offline")
    args = ap.parse_args()
    if args.self_test:
        self_test()
        return
    tmp = tempfile.mkdtemp(prefix="emberdeep-status-")   # a new, empty directory for the download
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
            for cid, stem in wanted():
                hit = find(entries, cid)
                if hit:
                    plan.append((cid, stem) + hit)
                else:
                    missing.append((cid, stem))
            for cid, stem, src, author, name in plan:
                print("%-14s %-14s <- %s (%s)" % (cid, stem + ".png", src, author))
            for cid, stem in missing:
                print("%-14s %-14s    none of %s in the pack: the stand-in stays" % (cid, stem + ".png", ", ".join("%s/%s" % c for c in CANDIDATES.get(cid, []))))
            if args.list:
                return
            manifest, total = {}, 0
            for cid, stem, src, author, name in plan:
                data = z.read(src)
                size = png_size(data)
                if size is None or len(data) > MAX_BYTES or not (16 <= size[0] <= 1024 and 16 <= size[1] <= 1024):
                    print("skipped %s: not a sane PNG" % src)
                    continue
                total += len(data)
                if total > MAX_TOTAL:
                    sys.exit("the set would pass 3 MB: stopping")
                os.makedirs(DEST, exist_ok=True)
                with open(os.path.join(DEST, stem + ".png"), "wb") as f:
                    f.write(data)
                manifest[stem + ".png"] = {"condition": cid, "author": author, "icon": name,
                    "url": "https://game-icons.net/1x1/%s/%s.html" % (author, name), "license": LICENSE,
                    "sha256": hashlib.sha256(data).hexdigest(), "size": list(size)}
            with open(os.path.join(DEST, "SOURCES.json"), "w", encoding="utf-8") as f:
                json.dump({"pack": os.path.basename(path), "pack_sha256": digest, "license": LICENSE, "files": manifest}, f, indent=1, sort_keys=True)
            print("wrote %d icons (%d KB) and SOURCES.json to %s; %d stand-ins stay" % (len(manifest), total // 1024, DEST, len(missing)))
            print("credit these in CREDITS.md and game/data/credits.json (CC BY 3.0 asks for each author):")
            for line in credit_lines(manifest):
                print("  " + line)
            print("now run: .tools/godot --headless --path game --import")
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    main()
