#!/usr/bin/env python3
"""Fetch the interface fonts Emberdeep ships into game/ui/fonts/ again, from Google Fonts'
repository on GitHub (google/fonts, ofl/...), and check each file against the SHA-256 of the
copy in the repository (0.9.0 T1; docs/LEGAL.md "Fonts").

    python3 -I scripts/fetch-fonts.py            # fetch and check; write only what is missing
    python3 -I scripts/fetch-fonts.py --force    # fetch and overwrite (still checked)
    python3 -I scripts/fetch-fonts.py --check    # check the files on disk, fetch nothing

Then import them: .tools/godot --headless --path game --import

All the fonts are under the SIL Open Font License 1.1; the licence text of each is fetched with
it. Nothing fetched is run: each file is only read and written to a name of our own. A file whose
hash differs is refused (Google Fonts may have released a newer version: compare it, then update
the hash here and the version in docs/LEGAL.md on purpose).
"""
import argparse
import hashlib
import os
import sys
import tempfile
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEST = os.path.join(ROOT, "game", "ui", "fonts")
BASE = "https://raw.githubusercontent.com/google/fonts/main/ofl/"
# (name in game/ui/fonts, path under ofl/, SHA-256)
FILES = [
    ("AtkinsonHyperlegible-Regular.ttf", "atkinsonhyperlegible/AtkinsonHyperlegible-Regular.ttf",
     "7fb917c89019896d0b52ee84b7cbb3304c18cb90b19a62f5e32712bd23e97669"),
    ("AtkinsonHyperlegible-Bold.ttf", "atkinsonhyperlegible/AtkinsonHyperlegible-Bold.ttf",
     "5a3b0c8cc8ca545155150b4512a1fa248298df121c50d6557e651e61fbdab92f"),
    ("AtkinsonHyperlegible-Italic.ttf", "atkinsonhyperlegible/AtkinsonHyperlegible-Italic.ttf",
     "021beda4d3c6edfc78872e436d74009f9a1bcb294331908fe5747c61d3dcc514"),
    ("AtkinsonHyperlegible-BoldItalic.ttf", "atkinsonhyperlegible/AtkinsonHyperlegible-BoldItalic.ttf",
     "7a46f1b0ef2f64b61065c1a6b5a11fcb9b019b44062d88ba121a083cc39e86bf"),
    ("OFL-AtkinsonHyperlegible.txt", "atkinsonhyperlegible/OFL.txt",
     "f32d22b3908fcad2c86a74000614ec22e6a7f66ea7e867e616026a27aebdc143"),
    ("OpenSans-Variable.ttf", "opensans/OpenSans%5Bwdth,wght%5D.ttf",
     "36643644f318a812aab2d2ed3bb98f8cf0872527f835fe9398d95fe6b9adb878"),
    ("OFL-OpenSans.txt", "opensans/OFL.txt",
     "fbbbcfef55318de350562559b671360de6d597112ecc5c73881b05092db89602"),
]


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--force", action="store_true", help="overwrite files that are there")
    ap.add_argument("--check", action="store_true", help="only check the files on disk")
    args = ap.parse_args()
    bad = 0
    for name, src, want in FILES:
        path = os.path.join(DEST, name)
        if args.check or (os.path.exists(path) and not args.force):
            have = sha256(open(path, "rb").read()) if os.path.exists(path) else "missing"
            ok = have == want
            print(("ok      " if ok else "DIFFERS ") + name + ("" if ok else " (%s)" % have))
            bad += 0 if ok else 1
            continue
        req = urllib.request.Request(BASE + src, headers={"User-Agent": "emberdeep-fetch-fonts"})
        with urllib.request.urlopen(req, timeout=60) as r:
            data = r.read()
        if sha256(data) != want:
            print("REFUSED %s: SHA-256 %s, want %s" % (name, sha256(data), want))
            bad += 1
            continue
        with tempfile.NamedTemporaryFile(dir=DEST, delete=False) as tmp:
            tmp.write(data)
        os.replace(tmp.name, path)
        print("fetched " + name)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
