#!/usr/bin/env python3
"""Writes game/data/dev/generated.json: the SHA-256 of every picture
scripts/make-placeholders.py writes, so the dev panel's gallery can tell a generated
stand-in picture from the owner's own file (docs/DEBUG.md, "Dev mode"). Sounds are not
listed here: game/audio/STANDINS.json (the sound manifest, refreshed by
make-placeholders.py and fetch-standins.py) says the same for every audio file. Standard
library only.

    scripts/list-generated.py           write the list
    scripts/list-generated.py --check   exit 1 if the list is out of step with make-placeholders.py
"""
import hashlib
import importlib.util
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE.parent / "game" / "data" / "dev" / "generated.json"

spec = importlib.util.spec_from_file_location("make_placeholders", HERE / "make-placeholders.py")
mp = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mp)

files = mp.art()
data = {
    "_note": "Written by scripts/list-generated.py: the SHA-256 of every picture scripts/make-placeholders.py writes. "
             "The dev panel's gallery calls a picture whose bytes match 'generated'; sounds are in game/audio/STANDINS.json. Not game rules.",
    "files": {path: hashlib.sha256(blob).hexdigest() for path, blob in sorted(files.items())},
}
text = json.dumps(data, indent=1, sort_keys=False) + "\n"
if "--check" in sys.argv:
    same = OUT.is_file() and OUT.read_text() == text
    print("generated.json is %s (%d files)" % ("up to date" if same else "OUT OF STEP: run scripts/list-generated.py", len(files)))
    sys.exit(0 if same else 1)
OUT.parent.mkdir(parents=True, exist_ok=True)
OUT.write_text(text)
print("wrote %s (%d files)" % (OUT, len(files)))
