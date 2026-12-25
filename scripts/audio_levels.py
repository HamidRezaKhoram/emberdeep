"""Loudness targets and the sound manifest, shared by make-placeholders.py and
fetch-standins.py (standard library only). docs/ASSETS.md "Loudness" and "The sound manifest".

Loudness here is the loudest 50 ms window's RMS, in dB below full scale: it follows how loud a
short sound feels better than its peak or its whole-file RMS. Every sound effect is set to its
group's target, then turned down if its peak would pass PEAK_CEILING_DB (no clipping, with room
for the pitch jitter and for Vorbis's small overshoot).
"""
import hashlib
import json
import math
from pathlib import Path

PEAK_CEILING_DB = -1.0
WINDOW_SECS = 0.05

# target loudness (dB) by group; a name's group is the first that lists it, else "sfx"
TARGETS = {"quiet": -26.0, "ui": -22.0, "sfx": -18.0, "loud": -15.0}
GROUPS = {
    "quiet": ["step", "search", "gm_speak", "dice_roll", "ui_hover", "ui_slide", "monster_miss",
              "attack_miss", "lock_picked", "turn_start", "inspiration_armed", "condition_off"],
    "loud": ["attack_crit", "hero_down", "hero_die", "door_forced", "door_blocked", "trap_triggered"],
}
# ok range for any sound effect file, the owner's included (tests check it; out of it only warns)
SANE_RANGE = (-34.0, -10.0)

MANIFEST_PATH = Path(__file__).resolve().parent.parent / "game" / "audio" / "STANDINS.json"
ALLOWED_LICENSES = ["CC0", "CC-BY-3.0", "CC-BY-4.0", "OFL", "own"]
MANIFEST_NOTE = (
    "Where every file under game/audio/ came from (docs/ASSETS.md, 'The sound manifest'). status: generated "
    "(scripts/make-placeholders.py), standin (an open-licence file from scripts/fetch-standins.py) or owner. "
    "A file whose sha256 no longer matches its entry counts as the owner's. Written by the scripts; "
    "make-placeholders.py refreshes it.")


def base_name(stem):
    """'step_2' -> 'step': the sound a variant belongs to."""
    head, _, tail = stem.rpartition("_")
    return head if head and tail.isdigit() and 2 <= int(tail) <= 9 else stem


def target_db(name):
    name = base_name(name)
    for group, names in GROUPS.items():
        if name in names:
            return TARGETS[group]
    return TARGETS["ui"] if name.startswith("ui_") else TARGETS["sfx"]


def db(x):
    return 20 * math.log10(max(x, 1e-9))


def measure(samples, rate):
    """(peak dB, loudness dB) of float samples in -1..1."""
    if not samples:
        return (-180.0, -180.0)
    peak = max(abs(s) for s in samples)
    win = max(1, int(WINDOW_SECS * rate))
    hop = max(1, win // 5)
    sq = [s * s for s in samples]
    best, acc = 0.0, sum(sq[:win])
    best = acc / min(win, len(sq))
    for i in range(hop, max(1, len(sq) - win + 1), hop):
        acc = sum(sq[i:i + win])
        best = max(best, acc / win)
    return (db(peak), db(math.sqrt(best)))


def gain_for(samples, rate, name):
    """The gain (linear) that brings a sound to its target without passing the ceiling."""
    peak, loud = measure(samples, rate)
    if peak <= -170:
        return 1.0
    g_db = target_db(name) - loud
    g_db = min(g_db, PEAK_CEILING_DB - 0.05 - peak)
    return 10 ** (g_db / 20)


def level(samples, rate, name):
    g = gain_for(samples, rate, name)
    return [s * g for s in samples]


def sha256(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def load_manifest(path=MANIFEST_PATH):
    if Path(path).is_file():
        data = json.loads(Path(path).read_text())
    else:
        data = {}
    data.setdefault("sources", {})
    data.setdefault("files", {})
    return data


def save_manifest(data, path=MANIFEST_PATH):
    # one entry per line, so a diff shows which files changed
    def block(d):
        rows = ["  %s: %s" % (json.dumps(k), json.dumps(v, ensure_ascii=False)) for k, v in sorted(d.items())]
        return "{\n" + ",\n".join(rows) + "\n }"
    text = '{\n "_note": %s,\n "schema": 1,\n "sources": %s,\n "files": %s\n}\n' % (
        json.dumps(MANIFEST_NOTE), block(data["sources"]), block(data["files"]))
    json.loads(text)
    Path(path).write_text(text)


def status_of(data, rel, audio_dir):
    """generated | standin | owner | missing, as the game's SoundManifest reads it."""
    p = Path(audio_dir) / rel
    if not p.is_file():
        return "missing"
    e = data["files"].get(rel)
    if not e:
        return "owner"
    st = e.get("status", "owner")
    if st != "owner" and e.get("sha256") != sha256(p):
        return "owner"
    return st
